import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../launcher/launcher_providers.dart';
import '../launcher/runtime_paths.dart';
import '../platform/denial_bridge_provider.dart';
import 'display_layout.dart';
import 'screen_recorder_command.dart';
import 'screen_recording_file.dart';
import 'screen_recording_follow.dart';

/// Screen recording through the optional `screen-record` program
/// (Phonewave's services/screen/screen-record). Without the program on
/// `PATH` there is nothing to record with and the shade offers no tile.
///
/// The shell starts `screen-record capture` with its own ffmpeg arguments
/// (the output's own size, the system's sound, `Recording-….mp4`) and stops
/// it with SIGINT. While a recording runs, `$XDG_RUNTIME_DIR/screen-record`
/// names its process and its file, and the file goes once the video is
/// finished; the state follows that file. The plain `screen-record` keeps
/// the same file, so a recording it started shows, stops and ends here the
/// same way.
class ScreenRecordingState {
  const ScreenRecordingState({
    this.available = false,
    this.recording = false,
    this.busy = false,
    this.startedAt,
  });

  final bool available;
  final bool recording;

  /// Asked to start or stop, and the program has not answered yet.
  final bool busy;

  /// When the recording running began.
  final DateTime? startedAt;
}

/// What happens to a recording, for the preview card.
sealed class ScreenRecordingEvent {
  const ScreenRecordingEvent();
}

/// A recording is about to start: whatever must stay out of it leaves the
/// screen now. Capture begins two frames later.
final class ScreenRecordingStarting extends ScreenRecordingEvent {
  const ScreenRecordingStarting();
}

/// A recording has ended and its video is on disk.
final class ScreenRecordingSaved extends ScreenRecordingEvent {
  const ScreenRecordingSaved(this.file);

  final ScreenRecordingFile file;
}

/// A recording did not start, or ended without a video.
final class ScreenRecordingFailed extends ScreenRecordingEvent {
  const ScreenRecordingFailed();
}

final screenRecordingProvider =
    NotifierProvider<ScreenRecordingController, ScreenRecordingState>(
      ScreenRecordingController.new,
    );

class ScreenRecordingController extends Notifier<ScreenRecordingState> {
  /// How long a start or stop may take before the tile stops waiting.
  static const _answer = Duration(seconds: 5);

  String? _program;
  File? _state;
  File? _exit;
  Timer? _waiting;
  Map<String, String> _environment = const {};
  ScreenRecordingFollow _follow = const ScreenRecordingFollow();
  final StreamController<ScreenRecordingEvent> _events =
      StreamController<ScreenRecordingEvent>.broadcast(sync: true);

  /// Recordings starting and ending, whoever started them.
  Stream<ScreenRecordingEvent> get events => _events.stream;

  @override
  ScreenRecordingState build() {
    final paths = ref.watch(runtimePathsProvider);
    final program = _find(paths);
    final runtime = paths.environment['XDG_RUNTIME_DIR'] ?? '';
    _program = program;
    _environment = paths.environment;
    ref.onDispose(() => unawaited(_events.close()));
    if (program == null || runtime.isEmpty) return const ScreenRecordingState();
    final file = File(p.join(runtime, ScreenRecorder.stateName));
    _state = file;
    _exit = File(p.join(runtime, ScreenRecorder.exitName));
    // The files are written aside and renamed into place.
    const names = {ScreenRecorder.stateName, ScreenRecorder.exitName};
    final subscription = Directory(runtime)
        .watch()
        .where(
          (event) =>
              names.contains(p.basename(event.path)) ||
              (event is FileSystemMoveEvent &&
                  names.contains(p.basename(event.destination ?? ''))),
        )
        .listen((_) => _read(), onError: (Object _) {});
    // Power plus Volume Up.
    final chord = ref
        .watch(denialBridgeProvider)
        .screenRecordingToggles
        .listen((_) => toggle());
    ref.onDispose(subscription.cancel);
    ref.onDispose(chord.cancel);
    ref.onDispose(() => _waiting?.cancel());
    // A recording that outlived the shell that started it goes on.
    final running = _running(file);
    _follow = ScreenRecordingFollow(running: running?.recording);
    return ScreenRecordingState(
      available: true,
      recording: running != null,
      startedAt: running?.since,
    );
  }

  /// Starts recording, or stops the recording running.
  void toggle() {
    if (_program == null || state.busy) return;
    if (state.recording) {
      _stop();
    } else {
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    final program = _program;
    final stateFile = _state;
    final exit = _exit;
    final directory = screenRecordingsDirectory(_environment);
    if (program == null ||
        stateFile == null ||
        exit == null ||
        directory == null) {
      return;
    }
    _wait();
    _events.add(const ScreenRecordingStarting());
    // The frame that drops what must stay out, then one more: the first may
    // still be rasterising when the recorder takes its first frame.
    for (var frame = 0; frame < 2; frame++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
    if (!ref.mounted) return;
    final file = p.join(directory, screenRecordingName(DateTime.now()));
    var launched = false;
    try {
      await Directory(directory).create(recursive: true);
      launched = ref
          .read(denialBridgeProvider)
          .launchApplication(
            screenRecorderLaunch(
              arguments: screenRecorderArguments(
                program: program,
                shorterSide: _shorterSide(),
                file: file,
                sound: _sound(),
              ),
              statePath: stateFile.path,
              exitPath: exit.path,
              file: file,
            ),
          );
    } on FileSystemException {
      // No place for the recording.
    }
    if (!ref.mounted) return;
    if (!launched) {
      _settle(const ScreenRecordingFollow());
      _events.add(const ScreenRecordingFailed());
      return;
    }
    _follow = _follow.launched(file);
  }

  void _stop() {
    final running = _follow.running;
    if (running == null) return;
    // What `screen-record stop` sends: the recorder finishes its file.
    if (!Process.killPid(running.pid, ProcessSignal.sigint)) {
      _read();
      return;
    }
    _wait();
  }

  /// Shows that the program has been asked, for [_answer] at most.
  void _wait() {
    state = ScreenRecordingState(
      available: true,
      recording: state.recording,
      busy: true,
      startedAt: state.startedAt,
    );
    _waiting?.cancel();
    _waiting = Timer(_answer, () => _read(patienceOver: true));
  }

  /// The pixels of the first output's shorter side, which `screen-record`
  /// scales to: its own size, so nothing is scaled.
  int _shorterSide() {
    final size = ref.read(displayLayoutProvider)?.mainOutput?.pixelSize;
    final side = size?.shortestSide.round() ?? 0;
    return side >= 2 ? side : 1080;
  }

  /// The system's sound when a PulseAudio server (pipewire-pulse) is there
  /// to record it from; a recording without sound otherwise.
  String? _sound() {
    final directory =
        _environment['PULSE_RUNTIME_PATH'] ??
        p.join(_environment['XDG_RUNTIME_DIR'] ?? '', 'pulse');
    final type = FileSystemEntity.typeSync(p.join(directory, 'native'));
    return type == FileSystemEntityType.unixDomainSock
        ? ScreenRecorder.systemSound
        : null;
  }

  /// Follows the state file and the exit file to where they are now.
  void _read({bool patienceOver = false}) {
    final file = _state;
    final exit = _exit;
    if (!ref.mounted || file == null || exit == null) return;
    final running = _running(file);
    final step = _follow.next(
      running: running?.recording,
      exited: exit.existsSync(),
      patienceOver: patienceOver,
    );
    if (step.ended != null || step.failed) {
      try {
        exit.deleteSync();
      } on FileSystemException {
        // The plain screen-record writes none.
      }
    }
    if (step.waiting) {
      _follow = step.follow;
      return;
    }
    _settle(step.follow, since: running?.since);
    if (step.failed) _events.add(const ScreenRecordingFailed());
    final ended = step.ended;
    if (ended != null) unawaited(_finish(ended));
  }

  void _settle(ScreenRecordingFollow follow, {DateTime? since}) {
    _follow = follow;
    _waiting?.cancel();
    _waiting = null;
    state = ScreenRecordingState(
      available: true,
      recording: follow.running != null,
      startedAt: follow.running == null ? null : since ?? state.startedAt,
    );
  }

  Future<void> _finish(String path) async {
    final recording = await readScreenRecording(
      path,
      environment: _environment,
    );
    if (!ref.mounted) return;
    _events.add(
      recording == null
          ? const ScreenRecordingFailed()
          : ScreenRecordingSaved(recording),
    );
  }

  /// The recording the state file names, if its process still runs: one
  /// that crashed leaves its file behind.
  static ({RunningRecording recording, DateTime since})? _running(File file) {
    try {
      final named = readScreenRecordState(file.readAsStringSync());
      if (named == null || !Directory('/proc/${named.pid}').existsSync()) {
        return null;
      }
      return (
        recording: RunningRecording(pid: named.pid, path: named.path),
        since: file.lastModifiedSync(),
      );
    } on FileSystemException {
      return null;
    }
  }

  static String? _find(RuntimePaths paths) {
    for (final directory in (paths.environment['PATH'] ?? '').split(':')) {
      if (directory.isEmpty) continue;
      final candidate = p.join(directory, ScreenRecorder.program);
      final stat = FileStat.statSync(candidate);
      if (stat.type == FileSystemEntityType.file && stat.mode & 0x49 != 0) {
        return candidate;
      }
    }
    return null;
  }
}

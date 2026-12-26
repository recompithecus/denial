import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show ImageDescriptor, ImmutableBuffer, Rect, Size;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../state/opened_over.dart';
import 'capture_removal.dart';
import 'clip_editor.dart';
import 'markup_editor.dart';
import 'markup_launch.dart';
import 'private_details.dart';
import 'private_details_tool.dart';
import 'screenshot_preview_state.dart';

/// `denial-redact`, run through deniald's launcher; null when it is not
/// installed, and the card never grows.
final privateDetailsToolProvider = Provider<PrivateDetailsTool?>((ref) {
  final program = DenialRedact.tool.resolve(
    Platform.environment['PATH'],
    _isExecutable,
  );
  if (program == null) return null;
  final bridge = ref.watch(denialBridgeProvider);
  final command = LaunchedCommand(
    launch: bridge.launchApplication,
    directory: '${_runtimeDirectory()}/denial',
  );
  return DenialRedactTool(program, command.call);
});

/// Settings › Privacy › After a screenshot, read at each screenshot.
final privateDetailsSwitchProvider = Provider<Future<bool> Function()>(
  (ref) =>
      () => PrivateDetailsSwitch.read(Platform.environment),
);

/// The post-capture preview card's state, and the work its buttons do.
final screenshotPreviewProvider =
    NotifierProvider<ScreenshotPreviewController, ScreenshotPreviewState>(
      ScreenshotPreviewController.new,
    );

class ScreenshotPreviewController extends Notifier<ScreenshotPreviewState> {
  final Stopwatch _clock = Stopwatch()..start();
  Timer? _timer;
  int _serial = 0;

  /// Hide or its Undo is running: a second tap waits for it.
  bool _hiding = false;

  /// The windows deniald last listed, and those open when the editor
  /// started: a window not among them is the editor's.
  Set<int> _windowIds = const {};
  Set<int>? _beforeEditor;
  late final Map<CaptureKind, String?> _editors = {
    for (final kind in CaptureKind.values)
      kind: _editorOf(kind)
          .resolve(Platform.environment['PATH'], _isExecutable),
  };

  Duration get _now => _clock.elapsed;

  static CaptureEditor _editorOf(CaptureKind kind) => switch (kind) {
    CaptureKind.screenshot => MarkupEditor.editor,
    CaptureKind.recording => ClipEditor.editor,
  };

  /// The editor for [capture], or null when it is not installed: the card
  /// then offers only Delete.
  String? editorFor(ScreenshotCapture capture) => _editors[capture.kind];

  @override
  ScreenshotPreviewState build() {
    final bridge = ref.watch(denialBridgeProvider);
    final events = bridge.screenshotEvents.listen(_screenshotEvent);
    final actions = bridge.shellActions.listen((event) {
      // A region selection is about to freeze the screen.
      if (event.action == DenialShellAction.screenshotPrepare &&
          event.requestId > 0) {
        unawaited(_clearFor(event.requestId));
      }
    });
    final windows = bridge.windowSnapshots.listen((snapshot) {
      final ids = {for (final window in snapshot.windows) window.windowId};
      final before = _beforeEditor;
      if (before != null && ids.any((id) => !before.contains(id))) {
        _beforeEditor = null;
        _set(ScreenshotPreviewMachine.handedOff(state));
      }
      _windowIds = ids;
    });
    final recordings = ref
        .watch(screenRecordingProvider.notifier)
        .events
        .listen(_recordingEvent);
    ref.onDispose(() {
      _timer?.cancel();
      unawaited(recordings.cancel());
      unawaited(events.cancel());
      unawaited(actions.cancel());
      unawaited(windows.cancel());
    });
    return const ScreenshotPreviewHidden();
  }

  /// Every change goes through here, so the card's clock follows it.
  void _set(ScreenshotPreviewState value) {
    final previous = state;
    state = value;
    if (previous case ScreenshotPreviewDeleted(:final capture)
        when !_keeps(value, capture)) {
      unawaited(_forget(capture));
    }
    _armTimer();
  }

  void _screenshotEvent(DenialScreenshotEvent event) {
    switch (event) {
      case DenialScreenshotPending(:final requestId):
        unawaited(_clearFor(requestId));
      case DenialScreenshotSaved():
        unawaited(_show(event));
    }
  }

  void _recordingEvent(ScreenRecordingEvent event) {
    switch (event) {
      case ScreenRecordingStarting():
        // The recorder waits two frames for this to leave the screen.
        if (state.visible) _set(ScreenshotPreviewMachine.cleared(state));
      case ScreenRecordingSaved(:final file):
        _showRecording(file);
      case ScreenRecordingFailed():
        _notice(PreviewNotice.recordingFailed);
    }
  }

  void _notice(PreviewNotice notice) =>
      _set(ScreenshotPreviewMachine.noticed(state, notice, _now));

  /// The card for a recording that has just ended, on the screen it shows:
  /// `screen-record` records the first output.
  void _showRecording(ScreenRecordingFile file) {
    final output = ref.read(displayLayoutProvider)?.mainOutput;
    final pixelSize =
        file.pixelSize ?? output?.pixelSize ?? const Size(1080, 1920);
    final shown = output?.logicalRect ?? Offset.zero & pixelSize;
    final capture = ScreenshotCapture(
      serial: ++_serial,
      kind: CaptureKind.recording,
      path: file.path,
      bytes: file.firstFrame ?? Uint8List(0),
      length: file.length,
      shown: shown,
      // The recording may be smaller than the screen it shows.
      scale: shown.width > 0 ? pixelSize.width / shown.width : 1,
      pixelSize: pixelSize,
      clipboardItemId: null,
      monitorId: null,
      region: false,
      fresh: true,
    );
    _set(ScreenshotPreviewMachine.captured(capture, _now));
  }

  Future<void> _show(DenialScreenshotSaved saved) async {
    final Uint8List bytes;
    try {
      bytes = await File(saved.path).readAsBytes();
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: cannot read ${saved.path}: $error');
      return;
    }
    final capture = ScreenshotCapture(
      serial: ++_serial,
      path: saved.path,
      bytes: bytes,
      shown: Rect.fromLTWH(saved.left, saved.top, saved.width, saved.height),
      scale: saved.scale,
      pixelSize: Size(
        saved.pixelWidth.toDouble(),
        saved.pixelHeight.toDouble(),
      ),
      clipboardItemId: saved.clipboardItemId,
      monitorId: saved.monitorId,
      region: saved.region,
      fresh: true,
    );
    _set(ScreenshotPreviewMachine.captured(capture, _now));
    unawaited(_check(capture));
  }

  /// Looks for private details in [capture]; finds grow its card. Every
  /// other outcome leaves today's card, to the pixel.
  Future<void> _check(ScreenshotCapture capture) async {
    final tool = ref.read(privateDetailsToolProvider);
    if (tool == null || !await ref.read(privateDetailsSwitchProvider)()) {
      return;
    }
    final preview =
        '${_runtimeDirectory()}/denial/redact-preview-$pid-${capture.serial}.png';
    final check = await tool.check(
      capture.path,
      scale: capture.scale,
      preview: preview,
    );
    if (check == null || !ref.mounted) return;
    Uint8List? bytes;
    final written = check.previewPath;
    if (written != null) {
      try {
        bytes = await File(written).readAsBytes();
        await File(written).delete();
      } on FileSystemException catch (error) {
        debugPrint('screenshot preview: no preview of the finds: $error');
      }
    }
    if (!ref.mounted) return;
    final details = PrivateDetails(check, preview: bytes);
    _set(ScreenshotPreviewMachine.found(state, capture.serial, details, _now));
  }

  /// Takes the card off screen for screenshot [requestId], then tells
  /// deniald once a frame without it is drawn.
  Future<void> _clearFor(int requestId) async {
    if (state.visible) {
      _set(ScreenshotPreviewMachine.cleared(state));
      // The frame that drops the card, then one more: the first may still
      // be rasterising when deniald composes the screenshot.
      for (var frame = 0; frame < 2; frame++) {
        SchedulerBinding.instance.scheduleFrame();
        await SchedulerBinding.instance.endOfFrame;
      }
    }
    ref.read(denialBridgeProvider).screenshotPrepared(requestId);
  }

  /// Whether [value] still shows [capture], deleted or brought back.
  static bool _keeps(ScreenshotPreviewState value, ScreenshotCapture capture) =>
      switch (value) {
        ScreenshotPreviewDeleted(capture: final kept) ||
        ScreenshotPreviewShown(
          capture: final kept,
        ) => kept.serial == capture.serial,
        _ => false,
      };

  /// How [capture]'s file goes at Delete and comes back at Undo.
  CaptureRemoval _removalOf(ScreenshotCapture capture) =>
      switch (capture.kind) {
        CaptureKind.screenshot => const RewrittenRemoval(),
        CaptureKind.recording => const SetAsideRemoval(),
      };

  Future<void> _forget(ScreenshotCapture capture) async {
    try {
      await _removalOf(capture).forget(capture);
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: cannot forget ${capture.path}: $error');
    }
  }

  /// The card's current state while it still shows [capture].
  ScreenshotPreviewShown? _showing(ScreenshotCapture capture) =>
      switch (state) {
        final ScreenshotPreviewShown shown
            when shown.capture.serial == capture.serial =>
          shown,
        _ => null,
      };

  /// Hides the finds in the file, in place, and puts the hidden image on
  /// the clipboard in the unhidden one's place.
  Future<void> hide() => _changeDetails(hidden: true);

  /// Puts the original back, in the file and on the clipboard.
  Future<void> unhide() => _changeDetails(hidden: false);

  Future<void> _changeDetails({required bool hidden}) async {
    final current = state;
    if (current is! ScreenshotPreviewShown || _hiding) return;
    final capture = current.capture;
    final details = capture.privateDetails;
    final tool = ref.read(privateDetailsToolProvider);
    if (details == null || details.hidden == hidden || tool == null) return;
    _hiding = true;
    try {
      final done = hidden
          ? await tool.hide(
              capture.path,
              check: details.check,
              scale: capture.scale,
            )
          : await tool.restore(capture.path);
      if (!done || !ref.mounted) return;
      final bytes = await File(capture.path).readAsBytes();
      final itemId = await _replaceClipboardItem(
        capture.clipboardItemId,
        capture.path,
      );
      if (!ref.mounted) return;
      final changed = capture.withDetails(
        details.withHidden(hidden),
        bytes: bytes,
        clipboardItemId: itemId,
      );
      _set(ScreenshotPreviewMachine.changed(state, changed, _now));
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: cannot read ${capture.path}: $error');
    } finally {
      _hiding = false;
    }
  }

  /// The clipboard item [itemId] now holds the file at [path]; returns its
  /// new ID. When the clipboard cannot take it, the item goes: an image
  /// the file no longer matches must not stay one paste away.
  Future<int?> _replaceClipboardItem(int? itemId, String path) async {
    if (itemId == null) return null;
    try {
      return await ref
          .read(clipboardHistoryServiceProvider)
          .replaceImage(itemId, path);
    } on Object catch (error) {
      debugPrint('screenshot preview: clipboard item $itemId: $error');
      await _forgetClipboardItem(itemId);
      return null;
    }
  }

  void hold() => _set(ScreenshotPreviewMachine.hold(state, _now));

  void release() => _set(ScreenshotPreviewMachine.release(state, _now));

  /// Swiped away, or Undo's time cut short by a swipe; the file stays.
  void dismiss() => _set(ScreenshotPreviewMachine.swiped(state));

  /// The leaving card's motion has ended.
  void left() => _set(ScreenshotPreviewMachine.left(state));

  /// Takes the file away at once, and its copy in the clipboard history;
  /// Undo can still bring the file back.
  Future<void> delete() async {
    final current = state;
    if (current is! ScreenshotPreviewShown) return;
    final capture = current.capture;
    try {
      await _removalOf(capture).remove(capture);
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: cannot delete ${capture.path}: $error');
      return;
    }
    unawaited(_forgetClipboardItem(capture.clipboardItemId));
    final shown = _showing(capture);
    if (shown != null) _set(ScreenshotPreviewMachine.deleted(shown, _now));
  }

  /// Brings the file back. The clipboard item stays gone.
  Future<void> undo() async {
    final current = state;
    if (current is! ScreenshotPreviewDeleted) return;
    final capture = current.capture;
    try {
      await _removalOf(capture).restore(capture);
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: cannot restore ${capture.path}: $error');
      return;
    }
    if (state case ScreenshotPreviewDeleted(:final capture)
        when capture.serial == current.capture.serial) {
      _set(ScreenshotPreviewMachine.undone(state, _now));
    }
  }

  /// Opens the editor on the card's capture; [from] is the thumbnail's rect
  /// on its output, where the editor's image grows from.
  Future<void> edit({required bool share, required Rect from}) async {
    final current = state;
    if (current is! ScreenshotPreviewShown) return;
    final capture = current.capture;
    final editor = editorFor(capture);
    if (editor == null) return;
    final result = await _resultPath(capture);
    if (result == null) {
      _notice(PreviewNotice.editorFailed);
      return;
    }
    // The editor opens over the app in front, as its dialog would: the
    // phone keeps that app, and closing the editor goes back to it.
    final over = ref.read(openedOverProvider.notifier)..openOverFront();
    final launched = ref
        .read(denialBridgeProvider)
        .launchApplication(
          markupLaunchArguments(
            editor: editor,
            arguments: switch (capture.kind) {
              CaptureKind.screenshot => markupArguments(
                file: capture.path,
                share: share,
                fresh: capture.fresh,
                scale: capture.scale,
                from: from,
              ),
              CaptureKind.recording => clipArguments(
                file: capture.path,
                share: share,
                fresh: capture.fresh,
                from: from,
              ),
            },
            resultPath: result.path,
          ),
        );
    if (!launched) {
      over.clear();
      debugPrint('screenshot preview: deniald refused to start $editor');
      _notice(PreviewNotice.editorFailed);
      return;
    }
    final shown = _showing(capture);
    if (shown != null) {
      _beforeEditor = _windowIds;
      _set(ScreenshotPreviewMachine.editing(shown));
    }
    unawaited(_awaitEditor(capture, result));
  }

  Future<File?> _resultPath(ScreenshotCapture capture) async {
    final serial = capture.serial;
    final name = _editorOf(capture.kind).resultName;
    final base = _runtimeDirectory();
    try {
      final directory = await Directory('$base/denial').create(recursive: true);
      return File('${directory.path}/$name-$pid-$serial.result');
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: no place for the editor result: $error');
      return null;
    }
  }

  /// Waits for the wrapper's result file; the editor may stay open for as
  /// long as the person works in it.
  Future<void> _awaitEditor(ScreenshotCapture capture, File result) async {
    while (!await result.exists()) {
      if (!ref.mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final String contents;
    try {
      contents = await result.readAsString();
      await result.delete();
    } on FileSystemException catch (error) {
      debugPrint('screenshot preview: cannot read the editor result: $error');
      return;
    }
    if (!ref.mounted) return;
    // Its process has ended, window and all.
    ref.read(openedOverProvider.notifier).clear();
    final ended = readMarkupResultFile(contents);
    final outcome = ended == null
        ? const MarkupFailed(null)
        : parseMarkupResult(ended.exitCode, ended.stdout);
    ScreenshotCapture? edited;
    if (outcome case MarkupSaved()) {
      if (outcome.redacted) {
        // The unredacted capture must not stay one paste away.
        unawaited(_forgetClipboardItem(capture.clipboardItemId));
      }
      edited = await _editedCapture(capture, outcome);
    } else if (outcome case MarkupFailed(:final exitCode)) {
      debugPrint('screenshot preview: the editor failed ($exitCode)');
    }
    if (!ref.mounted) return;
    _set(ScreenshotPreviewMachine.edited(state, capture, edited, _now));
    // An editor that could not run must not look like one that was closed;
    // a newer capture's card stays.
    if (outcome is MarkupFailed && state is ScreenshotPreviewHidden) {
      _notice(PreviewNotice.editorFailed);
    }
  }

  Future<ScreenshotCapture?> _editedCapture(
    ScreenshotCapture capture,
    MarkupSaved saved,
  ) async {
    if (capture.kind == CaptureKind.recording) {
      final file = await readScreenRecording(
        saved.path,
        environment: Platform.environment,
      );
      if (file == null) return null;
      return capture.editedRecording(
        serial: ++_serial,
        path: file.path,
        bytes: file.firstFrame ?? Uint8List(0),
        pixelSize: file.pixelSize ?? capture.pixelSize,
        length: file.length,
      );
    }
    try {
      final bytes = await File(saved.path).readAsBytes();
      final buffer = await ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ImageDescriptor.encoded(buffer);
      final size = Size(
        descriptor.width.toDouble(),
        descriptor.height.toDouble(),
      );
      descriptor.dispose();
      buffer.dispose();
      return capture.edited(
        saved,
        serial: ++_serial,
        bytes: bytes,
        pixelSize: size,
      );
    } on Object catch (error) {
      debugPrint('screenshot preview: cannot read the edit: $error');
      return null;
    }
  }

  Future<void> _forgetClipboardItem(int? itemId) async {
    if (itemId == null) return;
    try {
      await ref.read(clipboardHistoryServiceProvider).delete(itemId);
    } on Object catch (error) {
      // Already gone, or replaced and dropped from the history.
      debugPrint('screenshot preview: clipboard item $itemId: $error');
    }
  }

  void _armTimer() {
    _timer?.cancel();
    _timer = null;
    if (state case ScreenshotPreviewEditing(handingOff: true)) {
      _timer = Timer(ScreenshotPreviewEditing.handOffTime, () {
        _beforeEditor = null;
        if (ref.mounted) _set(ScreenshotPreviewMachine.handedOff(state));
      });
      return;
    }
    final until = switch (state) {
      ScreenshotPreviewShown(:final timer) => timer.deadline,
      ScreenshotPreviewDeleted(:final until) ||
      ScreenshotPreviewNoticed(:final until) => until,
      _ => null,
    };
    if (until == null) return;
    final wait = until - _now;
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (ref.mounted) _set(ScreenshotPreviewMachine.tick(state, _now));
    });
  }
}

/// `$XDG_RUNTIME_DIR`, else the system's temporary folder.
String _runtimeDirectory() {
  final runtime = Platform.environment['XDG_RUNTIME_DIR'];
  return runtime == null || runtime.isEmpty
      ? Directory.systemTemp.path
      : runtime;
}

bool _isExecutable(String path) {
  try {
    final stat = FileStat.statSync(path);
    return stat.type == FileSystemEntityType.file && stat.mode & 0x49 != 0;
  } on FileSystemException {
    return false;
  }
}

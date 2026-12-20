import 'dart:io';
import 'dart:ui' show Size;

import 'package:denial_flutter_sdk/src/state/screen_recorder_command.dart';
import 'package:denial_flutter_sdk/src/state/screen_recording_file.dart';
import 'package:denial_flutter_sdk/src/state/screen_recording_follow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('where a recording goes', () {
    test('XDG_VIDEOS_DIR, else Videos under the home', () {
      expect(
        screenRecordingsDirectory({'XDG_VIDEOS_DIR': '/v/', 'HOME': '/h'}),
        '/v/Screen recordings',
      );
      expect(
        screenRecordingsDirectory({'HOME': '/home/simon'}),
        '/home/simon/Videos/Screen recordings',
      );
      expect(
        screenRecordingsDirectory({'XDG_VIDEOS_DIR': 'Videos', 'HOME': '/h'}),
        '/h/Videos/Screen recordings',
      );
      expect(screenRecordingsDirectory(const {}), isNull);
    });

    test('Recording-YYYYMMDD-HHMMSS.mp4', () {
      expect(
        screenRecordingName(DateTime(2026, 12, 7, 9, 5, 3)),
        'Recording-20261207-090503.mp4',
      );
    });
  });

  group('the recorder\'s command', () {
    List<String> command({String? sound}) => screenRecorderArguments(
      program: '/bin/screen-record',
      shorterSide: 1216,
      file: '/v/Recording-1.mp4',
      sound: sound,
    );

    test('the output\'s own size, H.264 in a kill-safe MP4', () {
      final arguments = command();
      expect(arguments.sublist(0, 7), [
        '/bin/screen-record',
        'capture',
        '--size',
        '1216',
        '--fps',
        '60',
        '--',
      ]);
      expect(arguments, containsAllInOrder(['-c:v', 'libx264']));
      expect(arguments, containsAllInOrder(['-pix_fmt', 'yuv420p']));
      expect(
        arguments,
        containsAllInOrder(['-movflags', '+hybrid_fragmented']),
      );
      expect(arguments.sublist(arguments.length - 2), [
        '-n',
        '/v/Recording-1.mp4',
      ]);
    });

    test('without sound there is no second input and no audio track', () {
      final arguments = command();
      expect(arguments, isNot(contains('pulse')));
      expect(arguments, isNot(contains('-c:a')));
      expect(arguments, isNot(contains('-shortest')));
    });

    test('the system\'s sound is the input after the picture, as AAC', () {
      final arguments = command(sound: ScreenRecorder.systemSound);
      expect(
        arguments,
        containsAllInOrder([
          '--',
          '-f',
          'pulse',
          '-i',
          '@DEFAULT_MONITOR@',
          '-map',
          '0:v',
          '-map',
          '1:a',
          '-c:a',
          'aac',
          '-shortest',
        ]),
      );
    });
  });

  group('the wrapper', () {
    late Directory scratch;

    setUp(() => scratch = Directory.systemTemp.createTempSync('recorder'));
    tearDown(() => scratch.deleteSync(recursive: true));

    Future<Process> start(List<String> recorder) {
      final launch = screenRecorderLaunch(
        arguments: recorder,
        statePath: '${scratch.path}/screen-record',
        exitPath: '${scratch.path}/screen-record.exit',
        file: '/v/Recording-1.mp4',
      );
      return Process.start(launch.first, launch.sublist(1));
    }

    Future<void> until(bool Function() ready) async {
      for (var tries = 0; tries < 200 && !ready(); tries++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(ready(), isTrue);
    }

    test('names the recorder while it runs, and its exit after', () async {
      final state = File('${scratch.path}/screen-record');
      final exit = File('${scratch.path}/screen-record.exit');
      // A stand-in recorder: runs until it is told to stop, then exits 0.
      // A shell cannot trap the SIGINT the real recorder takes: `sh` starts
      // background jobs with it ignored, which only a program can undo.
      final wrapper = await start([
        '/bin/sh',
        '-c',
        'trap "exit 0" TERM; while :; do sleep 0.05; done',
      ]);
      await until(state.existsSync);
      final named = readScreenRecordState(state.readAsStringSync());
      expect(named?.path, '/v/Recording-1.mp4');
      expect(Directory('/proc/${named!.pid}').existsSync(), isTrue);
      expect(exit.existsSync(), isFalse);

      expect(Process.killPid(named.pid, ProcessSignal.sigterm), isTrue);
      expect(await wrapper.exitCode, 0);
      expect(state.existsSync(), isFalse);
      expect(exit.readAsStringSync().trim(), '0');
    });

    test('a recorder that cannot start leaves its exit status', () async {
      final wrapper = await start(['/nonexistent/screen-record', 'capture']);
      await wrapper.exitCode;
      expect(File('${scratch.path}/screen-record').existsSync(), isFalse);
      expect(
        File('${scratch.path}/screen-record.exit').readAsStringSync().trim(),
        '127',
      );
    });
  });

  group('the state file', () {
    test('a process and a file on two lines', () {
      final state = readScreenRecordState('4242\n/v/Screen recording 1.mp4\n');
      expect(state?.pid, 4242);
      expect(state?.path, '/v/Screen recording 1.mp4');
    });

    test('anything else names nothing', () {
      for (final contents in ['', '4242\n', 'x\n/v/a.mp4\n', '1\nrelative\n']) {
        expect(readScreenRecordState(contents), isNull, reason: contents);
      }
    });
  });

  group('following the recorder', () {
    const running = RunningRecording(pid: 7, path: '/v/a.mp4');

    ScreenRecordingStep look(
      ScreenRecordingFollow follow, {
      RunningRecording? running,
      bool exited = false,
      bool patienceOver = false,
    }) => follow.next(
      running: running,
      exited: exited,
      patienceOver: patienceOver,
    );

    test('a started recording is waited for, then runs, then ends', () {
      var follow = const ScreenRecordingFollow().launched('/v/a.mp4');
      var step = look(follow);
      expect(step.waiting, isTrue);
      step = look(step.follow, running: running);
      expect(step.waiting, isFalse);
      expect(step.follow.running?.pid, 7);
      follow = step.follow;
      step = look(follow, exited: true);
      expect(step.ended, '/v/a.mp4');
      expect(step.follow.running, isNull);
      expect(step.follow.launchedFile, isNull);
    });

    test('one that ended before it was seen still ends', () {
      final step = look(
        const ScreenRecordingFollow().launched('/v/a.mp4'),
        exited: true,
      );
      expect(step.ended, '/v/a.mp4');
      expect(step.failed, isFalse);
    });

    test('one that never shows fails when its time is over', () {
      final step = look(
        const ScreenRecordingFollow().launched('/v/a.mp4'),
        patienceOver: true,
      );
      expect(step.failed, isTrue);
      expect(step.ended, isNull);
      expect(step.follow.launchedFile, isNull);
    });

    test('the plain screen-record\'s recording ends without an exit', () {
      var step = look(const ScreenRecordingFollow(), running: running);
      expect(step.follow.running?.path, '/v/a.mp4');
      step = look(step.follow);
      expect(step.ended, '/v/a.mp4');
    });

    test('nothing started and nothing running is nothing', () {
      final step = look(const ScreenRecordingFollow(), patienceOver: true);
      expect(step.ended, isNull);
      expect(step.failed, isFalse);
      expect(step.waiting, isFalse);
    });
  });

  group('what ffmpeg says of a recording', () {
    const banner = '''
Input #0, mov,mp4,m4a,3gp,3g2,mj2, from '/v/Recording-20261207-090503.mp4':
  Duration: 00:01:08.25, start: 0.000000, bitrate: 20931 kb/s
  Stream #0:0[0x1](und): Video: h264 (Constrained Baseline) (avc1 / 0x31637661), yuv420p(progressive), 1216x2688, 20770 kb/s, 60 fps, 60 tbr, 15360 tbn (default)
  Stream #0:1[0x2](und): Audio: aac (LC) (mp4a / 0x6134706D), 48000 Hz, stereo, fltp, 160 kb/s (default)
Output #0, image2, to '/run/user/1000/denial/recording-1-0.png':
  Stream #0:0(und): Video: png, rgb24(pc, progressive), 217x480, q=2-31, 200 kb/s, 60 fps, 60 tbn (default)
''';

    test('the length and the picture\'s own size, not the frame\'s', () {
      final facts = readRecordingFacts(banner);
      expect(
        facts.length,
        const Duration(minutes: 1, seconds: 8, milliseconds: 250),
      );
      expect(facts.pixelSize, const Size(1216, 2688));
    });

    test('a size with a sample aspect ratio after it', () {
      final facts = readRecordingFacts(
        "  Duration: 00:00:05.98, start: 0\n"
        "  Stream #0:0: Video: h264 (High), yuv420p, 1080x2376 [SAR 1:1 DAR 5:11], 60 fps\n",
      );
      expect(facts.length, const Duration(seconds: 5, milliseconds: 980));
      expect(facts.pixelSize, const Size(1080, 2376));
    });

    test('nothing readable says nothing', () {
      final facts = readRecordingFacts('ffmpeg: not a video');
      expect(facts.length, isNull);
      expect(facts.pixelSize, isNull);
    });
  });

  group('reading a recording', () {
    late Directory scratch;

    setUp(() => scratch = Directory.systemTemp.createTempSync('recording'));
    tearDown(() => scratch.deleteSync(recursive: true));

    Map<String, String> environment() => {
      'XDG_RUNTIME_DIR': scratch.path,
      'PATH': '/bin:/usr/bin',
    };

    test('no file, or an empty one, is no recording', () async {
      expect(
        await readScreenRecording(
          '${scratch.path}/none.mp4',
          environment: environment(),
        ),
        isNull,
      );
      final empty = File('${scratch.path}/empty.mp4')..createSync();
      expect(
        await readScreenRecording(empty.path, environment: environment()),
        isNull,
      );
    });

    test('without ffmpeg the file is still a recording', () async {
      final video = File('${scratch.path}/a.mp4')..writeAsBytesSync([1, 2, 3]);
      final recording = await readScreenRecording(
        video.path,
        environment: environment(),
        encoder: '/nonexistent/ffmpeg',
      );
      expect(recording?.path, video.path);
      expect(recording?.length, isNull);
      expect(recording?.firstFrame, isNull);
    });

    test('a stand-in ffmpeg gives the frame, the length and the size', () async {
      // Writes its last argument and prints an input banner, as ffmpeg does.
      final encoder = File('${scratch.path}/ffmpeg')
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'for last; do :; done\n'
          'printf PNG > "\$last"\n'
          'echo "  Duration: 00:00:14.00, start: 0" >&2\n'
          'echo "  Stream #0:0: Video: h264, yuv420p, 1216x2688, 60 fps" >&2\n',
        );
      Process.runSync('chmod', ['+x', encoder.path]);
      final video = File('${scratch.path}/a.mp4')..writeAsBytesSync([1, 2, 3]);
      final recording = await readScreenRecording(
        video.path,
        environment: environment(),
        encoder: encoder.path,
      );
      expect(recording?.length, const Duration(seconds: 14));
      expect(recording?.pixelSize, const Size(1216, 2688));
      expect(String.fromCharCodes(recording!.firstFrame!), 'PNG');
      expect(Directory('${scratch.path}/denial').listSync(), isEmpty);
    });
  });
}

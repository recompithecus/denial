import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:denial_desktop/src/widgets/screenshot_preview/capture_removal.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/clip_editor.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/markup_editor.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/recording_time.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_state.dart';
import 'package:test/test.dart';

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

ScreenshotCapture recording(
  int serial, {
  String path = '/v/Recording-20261207-090503.mp4',
}) => ScreenshotCapture(
  serial: serial,
  kind: CaptureKind.recording,
  path: path,
  bytes: Uint8List.fromList([serial]),
  length: s(14),
  shown: const Rect.fromLTWH(0, 0, 608, 1344),
  scale: 2,
  pixelSize: const Size(1216, 2688),
  clipboardItemId: null,
  monitorId: null,
  region: false,
  fresh: true,
);

void main() {
  group('a recording\'s time', () {
    test('minutes and seconds, then hours', () {
      expect(recordingTimeLabel(Duration.zero), '0:00');
      expect(recordingTimeLabel(s(7.9)), '0:07');
      expect(recordingTimeLabel(s(14)), '0:14');
      expect(recordingTimeLabel(s(12 * 60 + 40)), '12:40');
      expect(recordingTimeLabel(s(3600 + 2 * 60 + 3)), '1:02:03');
      expect(recordingTimeLabel(s(-3)), '0:00');
    });
  });

  group('the recording editor', () {
    const from = Rect.fromLTWH(28, 1125.5, 54.29, 120);

    test('Edit opens the recording where its thumbnail is', () {
      expect(
        clipArguments(file: '/v/a.mp4', share: false, fresh: true, from: from),
        ['--fresh', '--from', '28,1125.5,54.29,120', '/v/a.mp4'],
      );
    });

    test('Share opens it at the Share sheet', () {
      expect(
        clipArguments(file: '/v/a.mp4', share: true, fresh: true, from: from),
        ['--fresh', '--share', '/v/a.mp4'],
      );
    });

    test('an edit saved beside the recording is not fresh', () {
      expect(
        clipArguments(file: '/v/b.mp4', share: false, fresh: false, from: from),
        ['--from', '28,1125.5,54.29,120', '/v/b.mp4'],
      );
    });

    test('denial-clip on PATH, else denial-apps\' own directory', () {
      expect(
        ClipEditor.editor.resolve(
          '/usr/local/bin:/usr/bin',
          (path) => path == '/usr/bin/denial-clip',
        ),
        '/usr/bin/denial-clip',
      );
      expect(
        ClipEditor.editor.resolve('/usr/bin', (path) => path.endsWith('-clip')),
        '/usr/bin/denial-clip',
      );
      expect(
        ClipEditor.editor.resolve(
          '/usr/bin',
          (path) => path == ClipEditor.installed,
        ),
        '/usr/lib/denial-apps/denial-clip',
      );
    });

    test('without it the card has no Edit or Share', () {
      expect(ClipEditor.editor.resolve('/usr/bin', (_) => false), isNull);
    });

    test('its result files do not collide with the screenshot editor\'s', () {
      expect(
        ClipEditor.editor.resultName,
        isNot(MarkupEditor.editor.resultName),
      );
    });
  });

  group('a recording\'s card', () {
    test('slides in; a screenshot\'s thumbnail still flies in', () {
      final shown = ScreenshotPreviewMachine.captured(
        recording(1),
        s(0),
      ) as ScreenshotPreviewShown;
      expect(shown.entry, ScreenshotPreviewEntry.slid);
      expect(shown.capture.length, s(14));
      final screenshot = ScreenshotCapture(
        serial: 2,
        path: '/s/a.png',
        bytes: Uint8List(1),
        shown: Rect.zero,
        scale: 2,
        pixelSize: const Size(10, 10),
        clipboardItemId: null,
        monitorId: null,
        region: false,
        fresh: true,
      );
      final still = ScreenshotPreviewMachine.captured(
        screenshot,
        s(0),
      ) as ScreenshotPreviewShown;
      expect(still.entry, ScreenshotPreviewEntry.captured);
      expect(still.capture.kind, CaptureKind.screenshot);
    });

    test('leaves the screen at once when a recording starts', () {
      final shown = ScreenshotPreviewMachine.captured(recording(1), s(0));
      expect(
        ScreenshotPreviewMachine.cleared(shown),
        isA<ScreenshotPreviewHidden>(),
      );
    });

    test('Delete, Undo and the timer are the screenshot card\'s', () {
      final shown = ScreenshotPreviewMachine.captured(recording(1), s(0));
      final deleted = ScreenshotPreviewMachine.deleted(shown, s(1));
      expect(deleted, isA<ScreenshotPreviewDeleted>());
      expect(
        ScreenshotPreviewMachine.tick(deleted, s(4.9)),
        isA<ScreenshotPreviewDeleted>(),
      );
      expect(
        ScreenshotPreviewMachine.tick(deleted, s(5)),
        isA<ScreenshotPreviewHidden>(),
      );
      final back = ScreenshotPreviewMachine.undone(
        deleted,
        s(2),
      ) as ScreenshotPreviewShown;
      expect(back.entry, ScreenshotPreviewEntry.undone);
      expect(
        ScreenshotPreviewMachine.tick(shown, s(5)),
        isA<ScreenshotPreviewLeaving>(),
      );
    });

    test('an edited recording comes back with its new frame and length', () {
      final original = recording(1);
      final edited = original.editedRecording(
        serial: 2,
        path: original.path,
        bytes: Uint8List.fromList([9]),
        pixelSize: const Size(1216, 1000),
        length: s(6),
      );
      expect(edited.kind, CaptureKind.recording);
      expect(edited.fresh, isTrue);
      expect(edited.length, s(6));
      final beside = original.editedRecording(
        serial: 3,
        path: '/v/other.mp4',
        bytes: Uint8List(0),
        pixelSize: const Size(1216, 2688),
        length: null,
      );
      expect(beside.fresh, isFalse);
      final editing = ScreenshotPreviewMachine.handedOff(
        ScreenshotPreviewMachine.editing(
          ScreenshotPreviewMachine.captured(original, s(0)),
        ),
      );
      final back = ScreenshotPreviewMachine.edited(
        editing,
        original,
        edited,
        s(30),
      ) as ScreenshotPreviewShown;
      expect(back.entry, ScreenshotPreviewEntry.edited);
      expect(back.capture.serial, 2);
    });
  });

  group('a line that says what went wrong', () {
    test('stays four seconds, or until it is swiped away', () {
      final noticed = ScreenshotPreviewMachine.noticed(
        const ScreenshotPreviewHidden(),
        PreviewNotice.recordingFailed,
        s(10),
      );
      expect(noticed.visible, isTrue);
      expect(
        ScreenshotPreviewMachine.tick(noticed, s(13.9)),
        isA<ScreenshotPreviewNoticed>(),
      );
      expect(
        ScreenshotPreviewMachine.tick(noticed, s(14)),
        isA<ScreenshotPreviewHidden>(),
      );
      expect(
        ScreenshotPreviewMachine.swiped(noticed),
        isA<ScreenshotPreviewHidden>(),
      );
    });

    test('is never in a screenshot or a recording', () {
      final noticed = ScreenshotPreviewMachine.noticed(
        const ScreenshotPreviewHidden(),
        PreviewNotice.editorFailed,
        s(0),
      );
      expect(
        ScreenshotPreviewMachine.cleared(noticed),
        isA<ScreenshotPreviewHidden>(),
      );
    });

    test('does not take the place of an open editor\'s card', () {
      final editing = ScreenshotPreviewMachine.handedOff(
        ScreenshotPreviewMachine.editing(
          ScreenshotPreviewMachine.captured(recording(1), s(0)),
        ),
      );
      expect(
        ScreenshotPreviewMachine.noticed(
          editing,
          PreviewNotice.recordingFailed,
          s(1),
        ),
        same(editing),
      );
    });
  });

  group('deleting a recording', () {
    late Directory scratch;

    setUp(() => scratch = Directory.systemTemp.createTempSync('recording'));
    tearDown(() => scratch.deleteSync(recursive: true));

    test('sets the file aside, hidden and not a video by name', () {
      expect(
        SetAsideRemoval.asideOf('/v/Screen recordings/Recording-1.mp4'),
        '/v/Screen recordings/.Recording-1.mp4.deleted',
      );
    });

    test('Undo brings the same file back; nothing is rewritten', () async {
      final file = File('${scratch.path}/Recording-1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final capture = recording(1, path: file.path);
      const removal = SetAsideRemoval();
      await removal.remove(capture);
      expect(file.existsSync(), isFalse);
      expect(scratch.listSync(), hasLength(1));
      await removal.restore(capture);
      expect(file.readAsBytesSync(), [1, 2, 3, 4]);
      expect(scratch.listSync(), hasLength(1));
    });

    test('once Undo is over the file is gone for good', () async {
      final file = File('${scratch.path}/Recording-1.mp4')
        ..writeAsBytesSync([1]);
      final capture = recording(1, path: file.path);
      const removal = SetAsideRemoval();
      await removal.remove(capture);
      await removal.forget(capture);
      expect(scratch.listSync(), isEmpty);
      // Forgetting what Undo already brought back deletes nothing.
      file.writeAsBytesSync([1]);
      await removal.forget(capture);
      expect(file.existsSync(), isTrue);
    });

    test('a screenshot is still deleted and written back', () async {
      final file = File('${scratch.path}/a.png')..writeAsBytesSync([7, 7]);
      final capture = ScreenshotCapture(
        serial: 1,
        path: file.path,
        bytes: Uint8List.fromList([7, 7]),
        shown: Rect.zero,
        scale: 1,
        pixelSize: const Size(1, 2),
        clipboardItemId: null,
        monitorId: null,
        region: false,
        fresh: true,
      );
      const removal = RewrittenRemoval();
      await removal.remove(capture);
      expect(scratch.listSync(), isEmpty);
      await removal.restore(capture);
      expect(file.readAsBytesSync(), [7, 7]);
    });
  });
}

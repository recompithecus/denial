import 'dart:typed_data';
import 'dart:ui';

import 'package:denial_desktop/src/widgets/screenshot_preview/markup_editor.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_state.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_timer.dart';
import 'package:test/test.dart';

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

ScreenshotCapture capture(int serial, {String path = '/s/a.png'}) =>
    ScreenshotCapture(
      serial: serial,
      path: path,
      bytes: Uint8List.fromList([serial]),
      shown: const Rect.fromLTWH(0, 0, 405, 896),
      scale: 3,
      pixelSize: const Size(1215, 2688),
      clipboardItemId: 70 + serial,
      monitorId: null,
      region: false,
      fresh: true,
    );

void main() {
  group('timer', () {
    test('leaves after the banner\'s five seconds', () {
      final timer = ScreenshotPreviewTimer.start(s(10));
      expect(timer.deadline, s(15));
      expect(timer.remaining(s(13)), s(2));
      expect(timer.remaining(s(16)), Duration.zero);
    });

    test('waits while held and keeps what was left', () {
      final held = ScreenshotPreviewTimer.start(s(0)).hold(s(1));
      expect(held.held, isTrue);
      expect(held.deadline, isNull);
      expect(held.remaining(s(60)), s(4));
      final released = held.release(s(60));
      expect(released.deadline, s(64));
    });

    test('gets at least two seconds back after a hold', () {
      final late = ScreenshotPreviewTimer.start(s(0)).hold(s(4.5));
      expect(late.remaining(s(9)), s(0.5));
      expect(late.release(s(9)).deadline, s(11));

      final exactly = ScreenshotPreviewTimer.start(s(0)).hold(s(3));
      expect(exactly.release(s(3)).deadline, s(5));
      final under = ScreenshotPreviewTimer.start(s(0)).hold(s(3.001));
      expect(under.release(s(3.001)).deadline, s(5.001));
    });

    test('holding twice or releasing a running timer changes nothing', () {
      final held = ScreenshotPreviewTimer.start(s(0)).hold(s(1));
      expect(held.hold(s(3)).remaining(s(3)), s(4));
      final running = ScreenshotPreviewTimer.start(s(0));
      expect(running.release(s(2)).deadline, s(5));
    });
  });

  group('card', () {
    test('a capture shows the card; it leaves when its time is up', () {
      var state = ScreenshotPreviewMachine.captured(capture(1), s(0));
      expect(state, isA<ScreenshotPreviewShown>());
      expect(ScreenshotPreviewMachine.tick(state, s(4.9)), same(state));
      state = ScreenshotPreviewMachine.tick(state, s(5));
      expect(state, isA<ScreenshotPreviewLeaving>());
      state = ScreenshotPreviewMachine.left(state);
      expect(state, isA<ScreenshotPreviewHidden>());
    });

    test('a held card stays past its time', () {
      var state = ScreenshotPreviewMachine.captured(capture(1), s(0));
      state = ScreenshotPreviewMachine.hold(state, s(1));
      expect(ScreenshotPreviewMachine.tick(state, s(30)), same(state));
      state = ScreenshotPreviewMachine.release(state, s(30));
      expect(ScreenshotPreviewMachine.tick(state, s(33.9)), same(state));
      expect(
        ScreenshotPreviewMachine.tick(state, s(34)),
        isA<ScreenshotPreviewLeaving>(),
      );
    });

    test('a new capture replaces the card, a deleted one included', () {
      final first = ScreenshotPreviewMachine.captured(capture(1), s(0));
      final deleted = ScreenshotPreviewMachine.deleted(first, s(1));
      final second = ScreenshotPreviewMachine.captured(capture(2), s(2));
      expect(deleted, isA<ScreenshotPreviewDeleted>());
      expect((second as ScreenshotPreviewShown).capture.serial, 2);
    });

    test('a swipe takes the card away; the file is not touched', () {
      final shown = ScreenshotPreviewMachine.captured(capture(1), s(0));
      expect(
        ScreenshotPreviewMachine.swiped(shown),
        isA<ScreenshotPreviewHidden>(),
      );
    });
  });

  group('delete and undo', () {
    test('Undo stays four seconds, then the deletion stands', () {
      final shown = ScreenshotPreviewMachine.captured(capture(1), s(0));
      final deleted = ScreenshotPreviewMachine.deleted(shown, s(2));
      expect(deleted, isA<ScreenshotPreviewDeleted>());
      expect((deleted as ScreenshotPreviewDeleted).capture.bytes, [1]);
      expect(ScreenshotPreviewMachine.tick(deleted, s(5.9)), same(deleted));
      expect(
        ScreenshotPreviewMachine.tick(deleted, s(6)),
        isA<ScreenshotPreviewHidden>(),
      );
    });

    test('Undo brings the card back with its full time', () {
      final shown = ScreenshotPreviewMachine.captured(capture(1), s(0));
      final deleted = ScreenshotPreviewMachine.deleted(shown, s(4.5));
      final back = ScreenshotPreviewMachine.undone(deleted, s(5));
      expect(back, isA<ScreenshotPreviewShown>());
      expect((back as ScreenshotPreviewShown).timer.deadline, s(10));
      expect(back.capture.serial, 1);
      expect(back.entry, ScreenshotPreviewEntry.undone);
    });

    test('Undo after the strip is gone does nothing', () {
      const hidden = ScreenshotPreviewHidden();
      expect(ScreenshotPreviewMachine.undone(hidden, s(1)), same(hidden));
    });
  });

  group('screenshot about to be taken', () {
    test('everything visible leaves at once; the editor keeps waiting', () {
      final shown = ScreenshotPreviewMachine.captured(capture(1), s(0));
      expect(shown.visible, isTrue);
      final cleared = ScreenshotPreviewMachine.cleared(shown);
      expect(cleared.visible, isFalse);
      final deleted = ScreenshotPreviewMachine.deleted(shown, s(1));
      expect(ScreenshotPreviewMachine.cleared(deleted).visible, isFalse);
      final editing = ScreenshotPreviewMachine.editing(shown);
      expect(editing.visible, isTrue);
      final waiting = ScreenshotPreviewMachine.cleared(editing);
      expect(waiting, isA<ScreenshotPreviewEditing>());
      expect(waiting.visible, isFalse);
      expect(ScreenshotPreviewMachine.cleared(waiting), same(waiting));
    });
  });

  group('editor', () {
    final original = capture(1);
    final editedCapture = original.edited(
      const MarkupSaved('/s/a.png', redacted: false),
      serial: 2,
      bytes: Uint8List.fromList([2]),
      pixelSize: const Size(1215, 2688),
    );

    test('a saved edit brings the card back with the edit', () {
      final editing = ScreenshotPreviewMachine.editing(
        ScreenshotPreviewMachine.captured(original, s(0)),
      );
      final back = ScreenshotPreviewMachine.edited(
        editing,
        original,
        editedCapture,
        s(20),
      );
      expect(back, isA<ScreenshotPreviewShown>());
      back as ScreenshotPreviewShown;
      expect(back.entry, ScreenshotPreviewEntry.edited);
      expect(back.capture.serial, 2);
      expect(back.timer.deadline, s(25));
      expect(back.capture.fresh, isTrue);
      expect(back.capture.clipboardItemId, original.clipboardItemId);
    });

    test('the card marks the image\'s place until the editor shows', () {
      final editing = ScreenshotPreviewMachine.editing(
        ScreenshotPreviewMachine.captured(original, s(0)),
      );
      expect(editing, isA<ScreenshotPreviewEditing>());
      expect((editing as ScreenshotPreviewEditing).handingOff, isTrue);
      final waiting = ScreenshotPreviewMachine.handedOff(editing);
      expect(waiting.visible, isFalse);
      expect((waiting as ScreenshotPreviewEditing).capture.serial, 1);
      expect(ScreenshotPreviewMachine.handedOff(waiting), same(waiting));
    });

    test('closing without saving leaves no card', () {
      final editing = ScreenshotPreviewMachine.editing(
        ScreenshotPreviewMachine.captured(original, s(0)),
      );
      expect(
        ScreenshotPreviewMachine.edited(editing, original, null, s(9)),
        isA<ScreenshotPreviewHidden>(),
      );
    });

    test('a newer capture\'s card is not replaced by an older edit', () {
      final newer = ScreenshotPreviewMachine.captured(capture(3), s(10));
      expect(
        ScreenshotPreviewMachine.edited(newer, original, editedCapture, s(11)),
        same(newer),
      );
    });

    test('a redacted edit forgets the unredacted clipboard item', () {
      final redacted = original.edited(
        const MarkupSaved('/s/a.png', redacted: true),
        serial: 2,
        bytes: Uint8List(0),
        pixelSize: const Size(10, 10),
      );
      expect(redacted.clipboardItemId, isNull);
    });

    test('an edit saved beside the capture is not fresh', () {
      final sibling = original.edited(
        const MarkupSaved('/s/a-edited.png', redacted: false),
        serial: 2,
        bytes: Uint8List(0),
        pixelSize: const Size(10, 10),
      );
      expect(sibling.fresh, isFalse);
      expect(sibling.path, '/s/a-edited.png');
    });
  });
}

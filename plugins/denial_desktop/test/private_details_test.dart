import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:denial_flutter_sdk/platform.dart' show SystemCommandArguments;

import 'package:denial_desktop/src/widgets/screenshot_preview/private_details.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/private_details_plan.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/private_details_tool.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_plan.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_state.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/screenshot_preview_timer.dart';
import 'package:test/test.dart';

/// The contract's own example (denial-redact-contract.md, section 2).
const String found =
    '{"v":1,"command":"check","status":"found","context":"screenshot",'
    '"path":"/home/simon/Pictures/Screenshots/Screenshot-1797.png",'
    '"width":1224,"height":2720,"count":3,"title":"3 private details",'
    '"kinds_text":"Email, phone number and card number","finds":['
    '{"kind":"email","label":"Email","boxes":[{"x":181.2,"y":820.4,"w":402.0,"h":41.5}]},'
    '{"kind":"phone","label":"Phone number","boxes":[{"x":700.0,"y":820.4,"w":120.0,"h":41.5},{"x":181.2,"y":862.0,"w":110.0,"h":41.5}]},'
    '{"kind":"card","label":"Card number","boxes":[{"x":812.0,"y":950.0,"w":250.0,"h":41.5}]}],'
    '"route":"phone-npu/ppocrv6-small","read_by":"This phone (NPU)",'
    '"timing":{"total_ms":231,"read_ms":182},'
    '"preview":"/run/user/1000/card-preview.png","skip":null}';

void main() {
  group('check output', () {
    test('found: the words, every box and the preview', () {
      final check = PrivateDetailsCheck.parse(found)!;
      expect(check.count, 3);
      expect(check.title, '3 private details');
      expect(check.kindsText, 'Email, phone number and card number');
      expect(check.boxes, hasLength(4));
      expect(check.boxes[1], const Rect.fromLTWH(700, 820.4, 120, 41.5));
      expect(check.previewPath, '/run/user/1000/card-preview.png');
      expect(check.unitBoxes.first.left, closeTo(181.2 / 1224, 1e-9));
      expect(check.json, found);
    });

    test('every other status, and anything unreadable, is silent', () {
      for (final status in ['nothing', 'skipped', 'off', 'failed']) {
        expect(
          PrivateDetailsCheck.parse(found.replaceFirst('"found"', '"$status"')),
          isNull,
          reason: status,
        );
      }
      for (final broken in [
        '',
        'not json',
        '[]',
        found.replaceFirst('"v":1', '"v":2'),
        found.replaceFirst('"count":3', '"count":0'),
        found.replaceFirst('"w":402.0', '"w":-1'),
        found.replaceFirst('"width":1224', '"width":0'),
      ]) {
        expect(PrivateDetailsCheck.parse(broken), isNull, reason: broken);
      }
    });

    test('a relative or missing preview is no preview', () {
      expect(
        PrivateDetailsCheck.parse(
          found.replaceFirst('"/run/user/1000/card-preview.png"', 'null'),
        )!.previewPath,
        isNull,
      );
      expect(
        PrivateDetailsCheck.parse(
          found.replaceFirst('"/run/user/1000/card-preview.png"', '"p.png"'),
        )!.previewPath,
        isNull,
      );
    });
  });

  group('the Privacy switch', () {
    test('on unless the document says false', () {
      expect(PrivateDetailsSwitch.fromDocument('{}'), isTrue);
      expect(PrivateDetailsSwitch.fromDocument('broken'), isTrue);
      expect(
        PrivateDetailsSwitch.fromDocument(
          '{"privacy":{"details":{"screenshot":false,"share":true}}}',
        ),
        isFalse,
      );
      expect(
        PrivateDetailsSwitch.fromDocument(
          '{"privacy":{"details":{"screenshot":"no"}}}',
        ),
        isTrue,
      );
    });

    test('the settings document the tool reads', () {
      expect(
        PrivateDetailsSwitch.settingsPath({'XDG_CONFIG_HOME': '/c'}),
        '/c/denial/settings.json',
      );
      expect(
        PrivateDetailsSwitch.settingsPath({'HOME': '/home/simon'}),
        '/home/simon/.config/denial/settings.json',
      );
      expect(PrivateDetailsSwitch.settingsPath({}), isNull);
    });
  });

  group('denial-redact command lines', () {
    test('check, hide with the check on stdin, restore', () async {
      final calls = <(List<String>, String?)>[];
      final tool = DenialRedactTool('/bin/denial-redact', (
        arguments, {
        stdin,
        required timeout,
      }) async {
        calls.add((arguments, stdin));
        return switch (arguments[1]) {
          'check' => (exitCode: 0, stdout: found),
          'hide' => (exitCode: 0, stdout: '{"v":1,"status":"hidden"}'),
          _ => (exitCode: 4, stdout: '{"v":1,"status":"no-original"}'),
        };
      });
      final check = await tool.check(
        '/s.png',
        scale: 2.25,
        preview: '/run/p.png',
      );
      expect(check?.count, 3);
      expect(await tool.hide('/s.png', check: check!, scale: 2.25), isTrue);
      expect(await tool.restore('/s.png'), isFalse);
      expect(calls[0].$1, [
        '/bin/denial-redact',
        'check',
        '/s.png',
        '--json',
        '--context',
        'screenshot',
        '--preview',
        '/run/p.png',
        '--scale',
        '2.25',
      ]);
      expect(calls[1].$1, [
        '/bin/denial-redact',
        'hide',
        '/s.png',
        '--json',
        '--keep-original',
        '--scale',
        '2.25',
        '--boxes',
        '-',
      ]);
      expect(calls[1].$2, found);
      expect(calls[2].$1, [
        '/bin/denial-redact',
        'restore',
        '/s.png',
        '--json',
      ]);
    });

    test('a failed or missing run changes nothing', () async {
      final tool = DenialRedactTool(
        '/bin/denial-redact',
        (arguments, {stdin, required timeout}) async => null,
      );
      expect(await tool.check('/s.png', scale: 1, preview: '/p.png'), isNull);
      final check = PrivateDetailsCheck.parse(found)!;
      expect(await tool.hide('/s.png', check: check, scale: 1), isFalse);
    });

    /// deniald's launcher, as the shell reaches it: it refuses what its
    /// decoder refuses (an empty argument among them), then starts it.
    LaunchedCommand launcher(Directory directory, List<List<String>> seen) =>
        LaunchedCommand(
          launch: (argv) {
            seen.add(argv);
            if (!SystemCommandArguments.accepted(argv)) return false;
            Process.start(argv.first, argv.sublist(1), runInShell: false);
            return true;
          },
          directory: directory.path,
          poll: const Duration(milliseconds: 10),
        );

    test('a command without stdin reaches the launcher and runs', () async {
      // The check takes no stdin. Its empty stdin argument made the
      // launcher refuse every check on asama (2026-12-21).
      final directory = await Directory.systemTemp.createTemp('redact-test');
      addTearDown(() => directory.delete(recursive: true));
      final seen = <List<String>>[];
      final ended = await launcher(directory, seen)([
        '/bin/sh',
        '-c',
        'cat; echo found',
      ], timeout: const Duration(seconds: 10));
      expect(SystemCommandArguments.accepted(seen.single), isTrue);
      expect(ended?.exitCode, 0);
      expect(ended?.stdout, 'found\n');
      expect(directory.listSync(), isEmpty);
    });

    test('every denial-redact command line is one the launcher takes', () {
      for (final (arguments, stdin) in [
        (
          DenialRedact.checkArguments('/s.png', scale: 2.25, preview: '/p.png'),
          false,
        ),
        (DenialRedact.hideArguments('/s.png', scale: 2.25), true),
        (DenialRedact.restoreArguments('/s.png'), false),
      ]) {
        final argv = LaunchedCommand.argv(
          ['/bin/denial-redact', ...arguments],
          result: '/run/r.result',
          input: stdin ? '/run/r.in' : LaunchedCommand.noInput,
        );
        expect(SystemCommandArguments.accepted(argv), isTrue, reason: '$argv');
      }
      expect(
        SystemCommandArguments.accepted(
          LaunchedCommand.argv(const ['/bin/true'], result: '/run/r.result'),
        ),
        isTrue,
      );
    });

    test('the wrapper keeps stdin, stdout and the exit status', () async {
      final directory = await Directory.systemTemp.createTemp('redact-test');
      addTearDown(() => directory.delete(recursive: true));
      final command = launcher(directory, []);
      final ended = await command(
        ['/bin/sh', '-c', 'cat; echo; echo done; exit 3'],
        stdin: '{"v":1}',
        timeout: const Duration(seconds: 10),
      );
      expect(ended?.exitCode, 3);
      expect(ended?.stdout, '{"v":1}\ndone\n');
      // The input and the result are gone.
      expect(directory.listSync(), isEmpty);
      final late = await command([
        '/bin/sh',
        '-c',
        'sleep 2',
      ], timeout: const Duration(milliseconds: 50));
      expect(late, isNull);
    });
  });

  group('grown card plan (the mock cardPlan)', () {
    ScreenshotPreviewLayout phone(
      Size output,
      Size capture, {
      bool hidden = false,
    }) => planPrivateDetails(
      capture,
      ScreenshotPreviewPlace.phone(output: output),
      hidden: hidden,
    );

    test('asama, 544 × 1209: a 460 × 352 card, the thumbnail 117 × 260', () {
      final layout = phone(const Size(544, 1209), const Size(544, 1209));
      expect(layout.card.size, const Size(460, 352));
      expect(layout.card.left, 16);
      expect(layout.card.bottom, 1209 - 24 - 16);
      expect(layout.thumbnailSlot, const Rect.fromLTWH(12, 12, 117, 260));
      final grown = layout.grown!;
      expect((grown.top, grown.rowsInGrid, grown.rows), (false, false, null));
      expect(grown.words.left, 12 + 117 + 8);
      expect(grown.words.right, 460 - 12);
      // Hide: full width, 56 lp, 12 lp under the thumbnail.
      expect(grown.hide, const Rect.fromLTWH(12, 284, 436, 56));
    });

    test('once hidden the button goes and the card is 68 lp shorter', () {
      final layout = phone(
        const Size(544, 1209),
        const Size(544, 1209),
        hidden: true,
      );
      expect(layout.grown!.hide, isNull);
      expect(layout.card.size, const Size(460, 284));
      expect(layout.card.bottom, 1209 - 24 - 16);
    });

    test('under 380 lp of card the words go across the top', () {
      final narrow = phone(const Size(411, 1000), const Size(411, 1000));
      expect(narrow.card.width, 379);
      expect(narrow.grown!.top, isTrue);
      expect(narrow.grown!.words, const Rect.fromLTWH(12, 12, 355, 72));
      expect(narrow.thumbnailSlot.top, 12 + 72 + 8);
      expect(narrow.grown!.rows!.left, narrow.thumbnailSlot.right + 8);
      final wider = phone(const Size(412, 1000), const Size(412, 1000));
      expect(wider.card.width, 380);
      expect(wider.grown!.top, isFalse);
    });

    test(
      'a turned phone: 560 lp wide, the three rows side by side, under 42 %',
      () {
        final turned = phone(const Size(1209, 544), const Size(1209, 544));
        expect(turned.card.width, 560);
        expect(turned.grown!.rowsInGrid, isTrue);
        expect(turned.card.height, 218);
        expect(turned.card.height, lessThanOrEqualTo(544 * 0.42));
        expect(turned.thumbnailSlot.size, const Size(198, 89));
        expect(turned.grown!.hide!.width, 560 - 24);
      },
    );

    test('the rows go side by side where the stack passes the height cap', () {
      // header 72 + rows 144 + Hide 68 + padding 24 = 308 lp; / 0.42 = 733.3.
      expect(
        phone(const Size(544, 734), const Size(544, 734)).grown!.rowsInGrid,
        isFalse,
      );
      expect(
        phone(const Size(544, 733), const Size(544, 733)).grown!.rowsInGrid,
        isTrue,
      );
    });

    test('the words take their measured height; the structure keeps 72', () {
      // Two lines of kinds measure 64 lp: the turned card is the mock's 210.
      final turned = planPrivateDetails(
        const Size(1209, 544),
        const ScreenshotPreviewPlace.phone(output: Size(1209, 544)),
        wordsHeight: 64,
      );
      expect(turned.card.height, 12 + 64 + 6 + 48 + 68 + 12);
      expect(turned.grown!.rowsInGrid, isTrue);
      // A title that wraps on a narrow card pushes the body down.
      final narrow = planPrivateDetails(
        const Size(300, 1000),
        const ScreenshotPreviewPlace.phone(output: Size(300, 1000)),
        wordsHeight: 100,
      );
      expect(narrow.grown!.words.height, 100);
      expect(narrow.thumbnailSlot.top, 12 + 100 + 8);
    });

    test('a small region is never zoomed past 2×', () {
      final tiny = phone(const Size(544, 1209), const Size(40, 20));
      expect(tiny.thumbnailSlot.size, const Size(80, 40));
    });

    test('on a desk: at most 560 lp, in the notification corner', () {
      final desk = planPrivateDetails(
        const Size(1440, 900),
        const ScreenshotPreviewPlace.desk(
          output: Size(1440, 900),
          side: ScreenshotPreviewSide.right,
          end: ScreenshotPreviewEnd.bottom,
          margin: 10,
        ),
      );
      expect(desk.card.width, 560);
      expect(desk.card.right, 1430);
      expect(desk.card.bottom, 890);
    });
  });

  group('the card with finds', () {
    ScreenshotCapture capture() => ScreenshotCapture(
      serial: 7,
      path: '/s.png',
      bytes: Uint8List(0),
      shown: Rect.zero,
      scale: 2.25,
      pixelSize: const Size(1224, 2720),
      clipboardItemId: 41,
      monitorId: null,
      region: false,
      fresh: true,
    );
    final details = PrivateDetails(
      PrivateDetailsCheck.parse(found)!,
      preview: null,
    );

    test('grows in place and stays 8 s; a held card stays held', () {
      final shown = ScreenshotPreviewMachine.captured(
        capture(),
        Duration.zero,
      ) as ScreenshotPreviewShown;
      expect(shown.timer.deadline, ScreenshotPreviewTimer.shown);
      const at = Duration(milliseconds: 300);
      final grown = ScreenshotPreviewMachine.found(
        shown,
        7,
        details,
        at,
      ) as ScreenshotPreviewShown;
      expect(grown.capture.privateDetails, same(details));
      expect(grown.capture.serial, 7);
      expect(grown.timer.deadline, at + const Duration(seconds: 8));
      final held = ScreenshotPreviewMachine.hold(shown, at);
      final grownHeld = ScreenshotPreviewMachine.found(
        held,
        7,
        details,
        at,
      ) as ScreenshotPreviewShown;
      expect(grownHeld.timer.held, isTrue);
      expect(grownHeld.timer.remaining(at), const Duration(seconds: 8));
    });

    test('finds for another capture, or a card that left, change nothing', () {
      final shown = ScreenshotPreviewMachine.captured(capture(), Duration.zero);
      expect(
        ScreenshotPreviewMachine.found(shown, 8, details, Duration.zero),
        same(shown),
      );
      const hidden = ScreenshotPreviewHidden();
      expect(
        ScreenshotPreviewMachine.found(hidden, 7, details, Duration.zero),
        same(hidden),
      );
    });

    test('Hide keeps the card, with the new clipboard item and 8 s again', () {
      final grown = ScreenshotPreviewMachine.found(
        ScreenshotPreviewMachine.captured(capture(), Duration.zero),
        7,
        details,
        Duration.zero,
      );
      const at = Duration(seconds: 6);
      final hiddenCapture = (grown as ScreenshotPreviewShown).capture
          .withDetails(details.withHidden(true), clipboardItemId: 42);
      final after = ScreenshotPreviewMachine.changed(
        grown,
        hiddenCapture,
        at,
      ) as ScreenshotPreviewShown;
      expect(after.capture.privateDetails!.hidden, isTrue);
      expect(after.capture.clipboardItemId, 42);
      expect(after.timer.deadline, at + const Duration(seconds: 8));
    });

    test('Delete and its Undo keep the finds; an edit drops them', () {
      final grown = ScreenshotPreviewMachine.found(
        ScreenshotPreviewMachine.captured(capture(), Duration.zero),
        7,
        details,
        Duration.zero,
      );
      final deleted = ScreenshotPreviewMachine.deleted(grown, Duration.zero);
      final back = ScreenshotPreviewMachine.undone(
        deleted,
        Duration.zero,
      ) as ScreenshotPreviewShown;
      expect(back.capture.privateDetails, same(details));
      expect(back.timer.deadline, const Duration(seconds: 8));
    });
  });
}

import 'dart:io';
import 'dart:ui';

import 'package:denial_desktop/src/widgets/screenshot_preview/markup_editor.dart';
import 'package:denial_desktop/src/widgets/screenshot_preview/markup_launch.dart';
import 'package:test/test.dart';

void main() {
  group('finding the editor', () {
    test('the first denial-markup on PATH wins', () {
      final found = resolveMarkupEditor(
        '/home/simon/.local/bin:relative/bin:/usr/bin/',
        (path) => path == '/usr/bin/denial-markup',
      );
      expect(found, '/usr/bin/denial-markup');
    });

    test('denial-apps\' own directory is the fallback', () {
      expect(
        resolveMarkupEditor(
          '/usr/bin',
          (path) => path == MarkupEditor.installed,
        ),
        '/usr/lib/denial-apps/denial-markup',
      );
    });

    test('without the editor the card has no Edit or Share', () {
      expect(resolveMarkupEditor(null, (_) => false), isNull);
      expect(resolveMarkupEditor('', (_) => false), isNull);
    });
  });

  group('arguments', () {
    test('a fresh capture, with its scale and the thumbnail\'s rect', () {
      expect(
        markupArguments(
          file: '/s/a.png',
          share: false,
          fresh: true,
          scale: 3,
          from: const Rect.fromLTWH(28, 712.5, 54.241071, 120),
        ),
        ['--fresh', '--scale', '3', '--from', '28,712.5,54.24,120', '/s/a.png'],
      );
    });

    test('Share opens the editor at its Share sheet', () {
      expect(
        markupArguments(
          file: '/s/b.png',
          share: true,
          fresh: false,
          scale: 1.25,
          from: const Rect.fromLTWH(0, 0, 10, 10),
        ),
        ['--share', '--scale', '1.25', '--from', '0,0,10,10', '/s/b.png'],
      );
    });
  });

  group('the editor\'s result', () {
    test('Done with a saved result', () {
      final result = parseMarkupResult(0, 'saved /s/a.png\n');
      expect(result, isA<MarkupSaved>());
      result as MarkupSaved;
      expect(result.path, '/s/a.png');
      expect(result.redacted, isFalse);
    });

    test('a path with spaces, and a redaction', () {
      final result = parseMarkupResult(
        0,
        'saved /s/My shots/a-edited.png\nredacted\n',
      ) as MarkupSaved;
      expect(result.path, '/s/My shots/a-edited.png');
      expect(result.redacted, isTrue);
    });

    test('closed without saving prints nothing', () {
      expect(parseMarkupResult(0, ''), isA<MarkupClosed>());
      expect(parseMarkupResult(0, '\n'), isA<MarkupClosed>());
    });

    test('a failure or an unreadable answer brings no card back', () {
      expect(
        (parseMarkupResult(1, 'saved /s/a.png') as MarkupFailed).exitCode,
        1,
      );
      expect(parseMarkupResult(null, ''), isA<MarkupFailed>());
      expect(parseMarkupResult(0, 'saved relative.png'), isA<MarkupFailed>());
      expect(parseMarkupResult(0, 'hello'), isA<MarkupFailed>());
    });
  });

  group('the launch wrapper', () {
    test('keeps the editor\'s output and exit status', () {
      expect(readMarkupResultFile('saved /s/a.png\nredacted\n\nexit 0\n'), (
        exitCode: 0,
        stdout: 'saved /s/a.png\nredacted\n',
      ));
      expect(readMarkupResultFile('\nexit 0\n'), (exitCode: 0, stdout: ''));
      expect(readMarkupResultFile('exit 127'), (exitCode: 127, stdout: ''));
      expect(readMarkupResultFile('saved /s/a.png\n'), isNull);
    });

    test('runs the editor through sh and reports how it ended', () async {
      final directory = await Directory.systemTemp.createTemp('markup');
      addTearDown(() => directory.delete(recursive: true));
      final result = '${directory.path}/run.result';
      // A stand-in editor: prints the contract's two lines, exits 0.
      final argv = markupLaunchArguments(
        editor: '/bin/sh',
        arguments: ['-c', 'echo "saved /s/x.png"; echo redacted'],
        resultPath: result,
      );
      final run = await Process.run(argv.first, argv.sublist(1));
      expect(run.exitCode, 0);
      final ended = readMarkupResultFile(await File(result).readAsString())!;
      expect(ended.exitCode, 0);
      final parsed = parseMarkupResult(ended.exitCode, ended.stdout);
      expect(parsed, isA<MarkupSaved>());
      expect((parsed as MarkupSaved).redacted, isTrue);
      expect(File('$result.part').existsSync(), isFalse);

      final failing = markupLaunchArguments(
        editor: '/bin/sh',
        arguments: ['-c', 'exit 3'],
        resultPath: '${directory.path}/fail.result',
      );
      await Process.run(failing.first, failing.sublist(1));
      expect(
        readMarkupResultFile(
          await File('${directory.path}/fail.result').readAsString(),
        )?.exitCode,
        3,
      );
    });
  });
}

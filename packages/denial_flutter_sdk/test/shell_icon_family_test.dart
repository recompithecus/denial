// A theme's icons: the files both readers share, and what makes a family.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:denial_flutter_sdk/environment.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_files.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _shared = 'theme_icons';
const _shape = '<svg viewBox="0 0 24 24"><path d="M1 1h2"/></svg>';

class _Settings extends ShellSettingsController {
  @override
  ShellSettings build() => const ShellSettings();

  void pick(String theme) => state = state.copyWith(
    appearance: state.appearance.copyWith(theme: theme),
  );
}

void main() {
  late Directory root;
  late List<String> log;
  final print = debugPrint;

  setUp(() {
    root = Directory.systemTemp.createTempSync('shell-icons-');
    log = [];
    debugPrint = (message, {wrapWidth}) => log.add(message ?? '');
  });
  tearDown(() {
    debugPrint = print;
    root.deleteSync(recursive: true);
  });

  List<File> files(String folder) => [
    for (final entry in Directory('$_shared/$folder').listSync())
      if (entry is File && entry.path.endsWith('.svg')) entry,
  ];

  /// The first [count] of the shell's meanings, whole, in package [id].
  String family(String id, {int? count, String svg = _shape, Object? theme}) {
    final folder = '${root.path}/denial/themes/$id';
    Directory('$folder/icons').createSync(recursive: true);
    for (final MapEntry(key: meaning, value: paired)
        in ShellIconMeanings.shell.entries.take(count ?? 1000)) {
      for (final name in [meaning, if (paired) '$meaning.on']) {
        File('$folder/icons/$name.svg').writeAsStringSync(svg);
      }
    }
    if (theme != null) {
      File('$folder/theme.json').writeAsStringSync(jsonEncode(theme));
    }
    return folder;
  }

  test('the shared folder is as it was written', () {
    for (final line in File('$_shared/SHA256SUMS').readAsLinesSync()) {
      final [sum, name] = line.split('  ');
      final bytes = File('$_shared/$name').readAsBytesSync();
      expect('${sha256.convert(bytes)}', sum, reason: name);
    }
  });

  test('the shell draws the meanings the shared list gives it', () {
    final list =
        jsonDecode(File('$_shared/meanings.json').readAsStringSync()) as Map;
    expect(ShellIconMeanings.shell, {
      for (final meaning in list['meanings'] as List)
        if ((meaning['readers'] as List).contains('shell'))
          meaning['name']: meaning['on'] == true,
    });
  });

  test('every good file gives what it says', () {
    expect(files('good'), isNotEmpty);
    for (final file in files('good')) {
      final expected = File(file.path.replaceFirst('.svg', '.txt'));
      expect(
        ShellIconDrawing.read(file.readAsBytesSync()).lines,
        expected.readAsLinesSync(),
        reason: file.path,
      );
    }
  });

  test('every bad file is refused', () {
    expect(files('bad'), isNotEmpty);
    for (final file in files('bad')) {
      expect(
        () => ShellIconDrawing.read(file.readAsBytesSync()),
        throwsFormatException,
        reason: file.path,
      );
    }
  });

  test('a blank file is not seen, and a good one is', () {
    for (final (folder, seen) in [('blank', false), ('good', true)]) {
      expect(files(folder), isNotEmpty);
      for (final file in files(folder)) {
        final drawing = ShellIconDrawing.read(file.readAsBytesSync());
        for (final width in [
          ShellIconFamily.thinnest,
          ShellIconFamily.denialStroke,
          ShellIconFamily.widest,
        ]) {
          expect(drawing.isSeen(width), seen, reason: '${file.path} at $width');
        }
      }
    }
  });

  test('a file cut or changed anywhere is read or refused', () {
    for (final file in files('good')) {
      final svg = file.readAsStringSync();
      for (var at = 0; at < svg.length; at++) {
        for (final changed in [
          svg.substring(0, at),
          for (final with_ in ['"', '<', 'é', '-', 'e', '.', '\u0000'])
            svg.replaceRange(at, at + 1, with_),
        ]) {
          try {
            ShellIconDrawing.parse(changed).isSeen(2);
          } on FormatException {
            // Refused.
          }
        }
      }
    }
  });

  test('a family needs four fifths of what the shell draws', () async {
    final all = ShellIconMeanings.shell.length;
    final least = (all * 0.8).ceil();
    expect(
      await ShellIconFamilies().read(family('enough', count: least)),
      isNotNull,
    );
    expect(log, isEmpty);
    final few = family('few', count: least - 1);
    expect(await ShellIconFamilies().read(few), isNull);
    expect(log.single, contains('${least - 1} of the $all'));
    log.clear();
    expect(await ShellIconFamilies().read('${root.path}/nowhere'), isNull);
    expect(log, isEmpty);
  });

  test('a change of nothing but an opacity is another family', () async {
    String part(num opacity) =>
        '<svg viewBox="0 0 24 24"><path d="M1 1h2" opacity="$opacity"/></svg>';
    final folder = family('faint', svg: part(0.5));
    final families = ShellIconFamilies();
    final before = (await families.read(folder))!;
    expect(before.glyph('search')!.parts.single.opacity, 0.5);
    File('$folder/icons/search.svg').writeAsStringSync(part(0.75));
    final after = (await families.read(folder))!;
    expect(after.glyph('search')!.parts.single.opacity, 0.75);
    expect(after.glyph('close')!.parts.single.opacity, 0.5);
    // The outlines are the same, so the engine keeps its one font.
    expect(after.glyph('search')!.font, before.glyph('search')!.font);
    // Written again without a change, it is the same family.
    File('$folder/icons/search.svg').writeAsStringSync(part(0.75));
    expect(identical(await families.read(folder), after), isTrue);
  });

  test('a bad file is left out alone, and half a pair with its half', () async {
    final folder = family('parts');
    File('$folder/icons/search.svg').writeAsStringSync('<svg>');
    File('$folder/icons/pin.on.svg').deleteSync();
    File('$folder/icons/no-such-meaning.svg').writeAsStringSync(_shape);
    for (final name in ['settings', 'trusted.on']) {
      File('$_shared/blank/transparent.svg')
          .copySync('$folder/icons/$name.svg');
    }
    final read = (await ShellIconFamilies().read(folder))!;
    expect(read.glyph('search'), isNull);
    expect(read.glyph('pin'), isNull);
    expect(read.glyph('close'), isNotNull);
    expect(read.glyph('night-light', on: true), isNotNull);
    expect(read.glyph('no-such-meaning'), isNull);
    // One that draws nothing is a missing one, and said once.
    expect(read.glyph('settings'), isNull);
    expect(read.glyph('trusted'), isNull);
    expect(read.glyph('trusted', on: true), isNull);
    expect(log, hasLength(3));
    expect(log, contains(contains('search.svg skipped')));
    expect(log, contains(contains('settings.svg skipped: it draws nothing')));
    expect(log, contains(contains('trusted.on.svg skipped: it draws')));
  });

  test('a thousand icons are the most, whatever is beside them', () async {
    final folder = family('many');
    final icons = Directory('$folder/icons');
    final families = ShellIconFamilies();
    final first = (await families.read(folder))!;
    final there = icons.listSync().length;
    for (var i = 0; i < 1500; i++) {
      File('${icons.path}/note-$i.txt').createSync();
    }
    File('${icons.path}/.svg').createSync();
    // Other files change nothing.
    expect(await families.read(folder), same(first));
    for (var i = there; i < ShellIconFamily.mostFiles; i++) {
      File('${icons.path}/more-$i.svg').writeAsStringSync(_shape);
    }
    expect(await families.read(folder), same(first));
    expect(await ShellIconFamilies().read(folder), isNotNull);
    expect(log, isEmpty);
    final more = File('${icons.path}/one-more.svg')..writeAsStringSync(_shape);
    expect(await families.read(folder), isNull);
    expect(await families.read(folder), isNull);
    expect(log.single, contains('1000 icons'));
    expect(await ShellIconFamilies().read(folder), isNull);
    more.deleteSync();
    expect(await families.read(folder), isNotNull);
  });

  test('the walk of a folder ends', () async {
    final folder = family('crowd');
    final icons = Directory('$folder/icons');
    final families = ShellIconFamilies();
    final first = (await families.read(folder))!;
    final there = icons.listSync().length;
    for (var i = there; i < ShellIconFamily.mostEntries; i++) {
      File('${icons.path}/note-$i').createSync();
    }
    expect(await families.read(folder), same(first));
    expect(await ShellIconFamilies().read(folder), isNotNull);
    File('${icons.path}/one-more').createSync();
    expect(await families.read(folder), isNull);
    expect(log.single, contains('10000 entries'));
    expect(await ShellIconFamilies().read(folder), isNull);
  });

  test('a pipe is not opened, and a link is followed', () async {
    final folder = family('links');
    for (final name in ['search', 'close']) {
      File('$folder/icons/$name.svg').deleteSync();
    }
    final made = Process.runSync('mkfifo', ['$folder/icons/search.svg']);
    expect(made.exitCode, 0);
    final elsewhere = File('${root.path}/close')..writeAsStringSync(_shape);
    Link('$folder/icons/close.svg').createSync(elsewhere.path);
    final read = (await ShellIconFamilies().read(folder))!;
    expect(read.glyph('search'), isNull);
    expect(read.glyph('close'), isNotNull);
  });

  test('icons.stroke is the theme\'s, else Denial\'s', () async {
    Future<double?> stroke(Object? icons) async {
      final folder = family('stroke', theme: {'format': 1, 'icons': ?icons});
      return (await ShellIconFamilies().read(folder))?.stroke;
    }

    expect(await stroke(null), ShellIconFamily.denialStroke);
    expect(await stroke(<String, Object>{}), ShellIconFamily.denialStroke);
    expect(await stroke({'stroke': 1.75}), 1.75);
    expect(await stroke({'stroke': 0.5}), 0.5);
    expect(await stroke({'stroke': 4}), 4);
    expect(log, isEmpty);
    for (final bad in [
      {'stroke': 0.49},
      {'stroke': 4.1},
      {'stroke': '2'},
      {'stroke': null},
      3,
    ]) {
      log.clear();
      expect(await stroke(bad), isNull, reason: '$bad');
      expect(log, hasLength(1));
    }
  });

  test(
    'icons hold without a shell section, and a bad stroke is theirs alone',
    () async {
      Future<(ShellThemeFiles, String)> read(Map<String, Object?> more) async {
        family('own', theme: {'format': 1, 'id': 'own', ...more});
        final files = ShellThemeFiles(['${root.path}/denial/themes']);
        await files.read('own');
        final said = log.join('\n');
        log.clear();
        return (files, said);
      }

      var (files, said) = await read({
        'icons': {'stroke': 1.75},
      });
      expect(files.iconsOf('own')?.stroke, 1.75);
      expect(said, isEmpty);

      (files, said) = await read({
        'icons': {'stroke': 1.75, 'plates': true},
      });
      expect(files.iconsOf('own')?.stroke, 1.75);
      expect(said, contains('unknown icons.plates'));

      (files, said) = await read({
        'icons': {'stroke': 9},
        'shell': <String, Object>{},
      });
      expect(files.iconsOf('own'), isNull);
      expect(await files.read('own'), isNotNull);
      expect(said, contains('icons.stroke'));

      // A refused file on a cold start brings nothing.
      (files, said) = await read({'format': 2});
      expect(files.iconsOf('own'), isNull);
      expect(said, contains('refused'));

      // A compiled theme written out keeps the stroke it is given.
      final written = ShellThemeFile.fileOf(
        const ShellDesignTokens(id: 'own'),
        iconStroke: 1.75,
      );
      (files, said) = await read(written);
      expect(files.iconsOf('own')?.stroke, 1.75);
      expect(said, isEmpty);
    },
  );

  test(
    'a family comes with its theme, and gives way to the next at once',
    () async {
      Object theme(String id, num stroke) => {
        'format': 1,
        'id': id,
        'icons': {'stroke': stroke},
        'shell': {
          'radii': {'panel': 10 * stroke},
        },
      };
      family('one', theme: theme('one', 1));
      family('two', theme: theme('two', 2));
      final container = ProviderContainer(
        overrides: [
          startupEnvironmentProvider.overrideWithValue(
            StartupEnvironment({
              'HOME': root.path,
              'XDG_DATA_HOME': root.path,
              'XDG_DATA_DIRS': '${root.path}/system',
            }),
          ),
          shellSettingsProvider.overrideWith(_Settings.new),
        ],
      );
      addTearDown(container.dispose);
      final settings =
          container.read(shellSettingsProvider.notifier) as _Settings;
      final seen = <double?>[];
      container.listen(shellThemeFileProvider, (before, now) {
        // Never the icons of one theme with the rest of another.
        expect(now.file?.radii.panel, now.icons == null ? null : isNotNull);
        if (now.icons case final icons?) {
          expect(now.file!.radii.panel, 10 * icons.stroke);
        }
        if (!identical(before?.icons, now.icons)) seen.add(now.icons?.stroke);
      });
      Future<void> until(int count) async {
        for (var i = 0; i < 500 && seen.length < count; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(seen, hasLength(count));
      }

      settings.pick('one');
      await until(1);
      settings.pick('two');
      await until(2);
      expect(seen, [1, 2]);

      // The same files again change nothing. An edit among many writes is
      // one step, or a few on a host so busy that the writes have gaps.
      family('two');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(seen, hasLength(2));
      final font = container
          .read(shellThemeFileProvider)
          .icons!
          .glyph('close')!;
      family('two', svg: _shape.replaceFirst('h2', 'h3'));
      for (var i = 0; i < 500 && seen.length < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(seen.skip(2), isNotEmpty);
      expect(seen.skip(2), everyElement(2));
      final edited = container.read(shellThemeFileProvider).icons!;
      expect(edited.glyph('close')!.font, isNot(font.font));

      final steps = seen.length;
      settings.pick('denial');
      await until(steps + 1);
      expect(seen.last, isNull);
    },
  );
}

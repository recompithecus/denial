// A theme as a folder, on a real file system: which of a folder and a file
// gives the theme, its fonts at run time, and what the shell follows.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:denial_flutter_sdk/src/theme/shell_theme_files.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_fonts.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_watch.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellSettings;
import 'package:denial_flutter_sdk/shell_theme.dart'
    show ShellDesignTokens, ShellThemeData;
import 'package:denial_flutter_sdk/src/icons/shell_engine_fonts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

String _theme(num base, {String family = '', String id = 'quiet'}) =>
    jsonEncode({
      'format': 1,
      'id': id,
      'shell': {
        'fontFamily': family,
        'radii': {'base': base},
        'type': {
          'roles': {
            'base': {
              'fontFamily': family,
              'fontFamilyFallback': [family, 'Somewhere Else'],
            },
          },
        },
      },
    });

/// How wide [family] sets a word: the engine's own way of saying which font
/// it found.
double _width(String? family) {
  final painter = TextPainter(
    text: TextSpan(
      text: 'Illicit iris 1111',
      style: TextStyle(fontFamily: family, fontSize: 40),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mono = File('assets/fonts/JetBrainsMono-Regular.ttf');
  final flex = File('assets/fonts/roboto_flex/RobotoFlex.ttf');
  late Directory root;
  late Directory home;
  late Directory system;
  late ShellThemeFiles files;
  late List<String> log;
  final print = debugPrint;

  File package([Directory? folder]) =>
      File('${(folder ?? home).path}/quiet/theme.json')
        ..parent.createSync(recursive: true);
  File single([Directory? folder]) =>
      File('${(folder ?? home).path}/quiet.json');
  Directory fonts() =>
      Directory('${home.path}/quiet/fonts')..createSync(recursive: true);

  setUp(() {
    root = Directory.systemTemp.createTempSync('theme-package-');
    home = Directory('${root.path}/home/denial/themes')
      ..createSync(recursive: true);
    system = Directory('${root.path}/system/denial/themes')
      ..createSync(recursive: true);
    files = ShellThemeFiles([home.path, system.path]);
    log = [];
    debugPrint = (message, {wrapWidth}) => log.add(message ?? '');
  });
  tearDown(() {
    debugPrint = print;
    root.deleteSync(recursive: true);
  });

  test(
    'the folder goes before the file, the first data dir before the next',
    () async {
      Future<double?> base() async => (await files.read('quiet'))?.radii.base;
      package(system).writeAsStringSync(_theme(1));
      expect(await base(), 1);
      single().writeAsStringSync(_theme(2));
      expect(await base(), 2);
      package().writeAsStringSync(_theme(3));
      expect(await base(), 3);
      // A bad one decides all the same.
      files = ShellThemeFiles([home.path, system.path]);
      package().writeAsStringSync('{');
      expect(await base(), isNull);
      // A folder without theme.json is no package.
      package().deleteSync();
      expect(await base(), 2);
      single().deleteSync();
      expect(await base(), 1);
    },
  );

  test('a package is named by its folder, and only an id opens one', () async {
    package().writeAsStringSync(_theme(3, id: 'other'));
    expect(await files.read('quiet'), isNull);
    expect(log.single, contains('is not the file name'));
    File('${root.path}/home/denial/theme.json').writeAsStringSync(_theme(3));
    for (final id in ['..', '.', 'quiet/fonts', '../themes/quiet']) {
      expect(await files.read(id), isNull, reason: id);
    }
  });

  test(
    'an id has at most 64 characters, in the files as in the settings',
    () async {
      String chosen(String id) => ShellSettings.fromJson({
        'appearance': {'theme': id},
      }).appearance.theme;
      for (final (length, taken) in [(64, true), (65, false)]) {
        final id = 'q' * length;
        File('${home.path}/$id.json').writeAsStringSync(_theme(3, id: id));
        expect((await files.read(id))?.radii.base, taken ? 3 : null);
        expect(chosen(id), taken ? id : isNot(id));
      }
      // Said once, whoever asks first.
      expect(log.single, contains('at most 64 characters, and this one 65'));
    },
  );

  test('a font names its families', () {
    expect(fontFamilies(mono.readAsBytesSync()), contains('JetBrains Mono'));
    expect(fontFamilies(flex.readAsBytesSync()), contains('Roboto Flex'));
    for (final (bad, why) in [
      (<int>[], 'cut short'),
      (utf8.encode('not a font at all'), 'not a TrueType'),
      (mono.readAsBytesSync().sublist(0, 5000), 'cut short'),
      ([0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 'no cmap'),
    ]) {
      expect(
        () => fontFamilies(Uint8List.fromList(bad)),
        throwsA(
          isA<FormatException>().having((e) => e.message, 'why', contains(why)),
        ),
      );
    }
  });

  test("a package's font is loaded for the theme alone", () async {
    final before = _width('JetBrains Mono');
    mono.copySync('${fonts().path}/mono.ttf');
    package().writeAsStringSync(_theme(3, family: 'JetBrains Mono'));
    final tokens = (await files.read('quiet'))!;
    // Under a name of its own, wherever the theme names the family.
    expect(tokens.fontFamily, isNot('JetBrains Mono'));
    expect(tokens.type.roles.base.fontFamily, tokens.fontFamily);
    expect(tokens.type.roles.base.fontFamilyFallback, [
      tokens.fontFamily,
      'Somewhere Else',
    ]);
    expect(_width(tokens.fontFamily), isNot(_width('No Such Family')));
    // Anyone else who names the family finds what was there before.
    expect(_width('JetBrains Mono'), before);
    expect(log, isEmpty);

    // Nothing changed: the same theme, and no font loaded again.
    expect(identical(await files.read('quiet'), tokens), isTrue);

    // Another font under the same family is another theme.
    flex.copySync('${fonts().path}/mono.ttf');
    package().writeAsStringSync(_theme(3, family: 'Roboto Flex'));
    final next = (await files.read('quiet'))!;
    expect(next.fontFamily, isNot(tokens.fontFamily));
    expect(_width(next.fontFamily), isNot(_width(tokens.fontFamily)));

    // Without the font, the family is the system's to find.
    fonts().deleteSync(recursive: true);
    expect((await files.read('quiet'))?.fontFamily, 'Roboto Flex');
  });

  test('a package gives its theme without its fonts too', () async {
    mono.copySync('${fonts().path}/mono.ttf');
    package().writeAsStringSync(_theme(3, family: 'JetBrains Mono'));
    final tokens = (await files.read('quiet'))!;
    final plain = tokens.withoutPackageFonts!;
    expect(isEngineFont(tokens.fontFamily), isTrue);
    expect(plain.fontFamily, 'JetBrains Mono');
    expect(plain.type.roles.base.fontFamily, 'JetBrains Mono');
    expect(plain.type.roles.base.fontFamilyFallback, [
      'JetBrains Mono',
      'Somewhere Else',
    ]);
    expect(plain.radii.base, 3);
    final theme = ShellThemeData(tokens: tokens);
    expect(theme.trusted.effectiveFontFamily, 'JetBrains Mono');
    expect(identical(theme.trusted, theme.trusted), isTrue);
    // The user's own font goes before the theme's, there as elsewhere.
    expect(
      theme.copyWith(fontFamily: 'Mine').trusted.effectiveFontFamily,
      'Mine',
    );

    // Such a name in the user's setting, or in a theme that is no file, does
    // not come through either.
    for (final own in [tokens.fontFamily, 'theme-icons-0', 'Theme-Font-0']) {
      for (final look in [
        ShellThemeData(fontFamily: own),
        ShellThemeData(
          tokens: ShellDesignTokens(id: 'compiled', fontFamily: own),
        ),
      ]) {
        expect(look.trusted.effectiveFontFamily, isEmpty, reason: own);
        expect(isEngineFont(look.trusted.text.base.fontFamily), isFalse);
      }
    }

    // Without fonts there is nothing to leave out.
    fonts().deleteSync(recursive: true);
    expect((await files.read('quiet'))!.withoutPackageFonts, isNull);
  });

  test('a file that names a font by the engine\'s name is refused', () async {
    for (final name in ['theme-font-0', 'theme-icons-0', ' Theme-Icons-1']) {
      log.clear();
      package().writeAsStringSync(_theme(3, family: name));
      expect(await files.read('quiet'), isNull, reason: name);
      expect(log.single, contains('not a name of the shell\'s own'));
    }
    // One that only sounds like it is somebody's font.
    package().writeAsStringSync(_theme(3, family: 'Theme Font'));
    expect((await files.read('quiet'))?.fontFamily, 'Theme Font');
  });

  test('a bad font is skipped, and the theme stands', () async {
    mono.copySync('${fonts().path}/a.ttf');
    File('${fonts().path}/b.ttf').writeAsStringSync('no font');
    File('${fonts().path}/c.otf')
        .writeAsBytesSync(Uint8List(ShellThemeFonts.maximumBytes + 1));
    File('${fonts().path}/notes.txt').writeAsStringSync('not looked at');
    Directory('${fonts().path}/d.ttf').createSync();
    package().writeAsStringSync(_theme(3, family: 'JetBrains Mono'));
    final tokens = await files.read('quiet');
    expect(tokens?.fontFamily, startsWith('theme-font-'));
    await files.read('quiet');
    expect(log, hasLength(2));
    expect(log.first, allOf(contains('b.ttf'), contains('not a TrueType')));
    expect(log.last, allOf(contains('c.otf'), contains('8 MiB')));
  });

  test('a theme has at most eight fonts', () async {
    for (var i = 0; i < 10; i++) {
      mono.copySync('${fonts().path}/$i.ttf');
    }
    package().writeAsStringSync(_theme(3));
    await files.read('quiet');
    expect(log, hasLength(2));
    expect(log, everyElement(contains('at most 8')));
  });

  test("a font through a link loads, as a Nix profile's", () async {
    final store = Directory('${root.path}/store')..createSync();
    mono.copySync('${store.path}/abc-mono.ttf');
    Link('${fonts().path}/mono.ttf').createSync('${store.path}/abc-mono.ttf');
    package().writeAsStringSync(_theme(3, family: 'JetBrains Mono'));
    expect((await files.read('quiet'))?.fontFamily, startsWith('theme-font-'));
  });

  test('every part of a package is followed', () async {
    var changes = 0;
    final watch = ShellThemeWatch(
      [home.path, system.path],
      'quiet',
      () => changes++,
    );
    addTearDown(watch.cancel);
    Future<void> changed(String what) async {
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (changes == 0) {
        if (DateTime.now().isAfter(deadline)) fail('not seen: $what');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      changes = 0;
      await watch.arm();
    }

    await watch.arm();
    final folder = Directory('${home.path}/quiet')..createSync();
    await changed('the folder made');
    File('${folder.path}/theme.json').writeAsStringSync(_theme(1));
    await changed('theme.json made');
    File('${folder.path}/.tmp')
      ..writeAsStringSync(_theme(2))
      ..renameSync('${folder.path}/theme.json');
    await changed('theme.json replaced');
    final fontFolder = Directory('${folder.path}/fonts')..createSync();
    await changed('fonts made');
    mono.copySync('${fontFolder.path}/a.ttf');
    await changed('a font added');
    File('${fontFolder.path}/a.ttf').deleteSync();
    await changed('a font deleted');
    // A whole package swapped in, as an installer does.
    final next = Directory('${home.path}/.next')..createSync();
    File('${next.path}/theme.json').writeAsStringSync(_theme(3));
    folder.renameSync('${home.path}/.old');
    next.renameSync(folder.path);
    await changed('the package swapped');
    File('${folder.path}/theme.json').writeAsStringSync(_theme(4));
    await changed('the new package edited');
    // The old one, and other names, are nobody's.
    File('${home.path}/.old/theme.json').writeAsStringSync(_theme(5));
    File('${folder.path}/README').writeAsStringSync('');
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(changes, 0);
  });

  test('two data dirs that are one folder share its watch', () async {
    Link('${root.path}/again').createSync('${root.path}/home');
    var changes = 0;
    final watch = ShellThemeWatch(
      [home.path, '${root.path}/again/denial/themes'],
      'quiet',
      () => changes++,
    );
    addTearDown(watch.cancel);
    await watch.arm();
    for (var i = 0; i < 3; i++) {
      changes = 0;
      single().writeAsStringSync(_theme(i));
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (changes == 0) {
        if (DateTime.now().isAfter(deadline)) fail('edit $i was not seen');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await watch.arm();
    }
  });
}

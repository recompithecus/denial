// Theme files on a real file system: which file gives a theme, what a bad
// one does, and that the shell follows a change without reading in between.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart' show RuntimePaths;
import 'package:denial_flutter_sdk/src/theme/shell_theme_files.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_watch.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/theme_fields.dart';

String _file({
  Object? id = 'quiet',
  Object? format = 1,
  Object? shell = const <String, Object?>{},
  Map<String, Object?> more = const {},
}) => jsonEncode({
  'format': format,
  'id': id,
  'name': 'Quiet',
  'shell': shell,
  ...more,
});

Map<String, Object?> _base(num base) => {
  'radii': {'base': base},
};

void main() {
  late Directory root;
  late Directory home;
  late Directory system;
  late ShellThemeFiles files;
  late List<String> log;
  final print = debugPrint;

  File file([String id = 'quiet', Directory? folder]) =>
      File('${(folder ?? home).path}/$id.json');

  setUp(() {
    root = Directory.systemTemp.createTempSync('theme-files-');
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

  test('surfaces stand beside the sections, for a file of either', () async {
    void write(Map<String, Object?> more, {bool shell = true}) =>
        file().writeAsStringSync(
          jsonEncode({
            'format': 1,
            'id': 'quiet',
            if (shell) 'shell': _base(6) else 'apps': <String, Object?>{},
            ...more,
          }),
        );
    write({'surfaces': 'opaque'});
    final opaque = (await files.read('quiet'))!;
    expect(opaque.surfaces, ShellSurfaces.opaque);
    write({'surfaces': 'opaque', 'name': 'Quiet'});
    expect(identical(await files.read('quiet'), opaque), isTrue);
    write({'surfaces': 'glass'});
    final glass = (await files.read('quiet'))!;
    expect(glass.surfaces, ShellSurfaces.glass);
    expect(glass.radii.base, 6);
    expect(log, isEmpty);

    // A wrong one refuses the theme, whichever section it has.
    for (final wrong in ['frosted', true, 1, <String>[]]) {
      write({'surfaces': wrong});
      expect(identical(await files.read('quiet'), glass), isTrue);
      write({'surfaces': wrong}, shell: false);
      expect(identical(await files.read('quiet'), glass), isTrue);
      expect(files.surfacesOf('quiet'), ShellSurfaces.glass);
    }
    expect(log, hasLength(8));
    expect(log, everyElement(contains('surfaces')));

    // The apps' alone: no tokens, and still what surfaces are made of.
    write({
      'surfaces': 'opaque',
      'suggests': {'accent': '#a9bfd8'},
    }, shell: false);
    expect(await files.read('quiet'), isNull);
    expect(files.surfacesOf('quiet'), ShellSurfaces.opaque);
    expect(files.accentOf('quiet'), const Color(0xffa9bfd8));

    // Where it was once is no field any more.
    log.clear();
    file().writeAsStringSync(_file(shell: {..._base(6), 'surfaces': 'opaque'}));
    expect((await files.read('quiet'))?.surfaces, isNull);
    expect(files.surfacesOf('quiet'), isNull);
    expect(log.single, contains('shell.surfaces'));
  });

  test("a file's surfaces apply to the theme the build has", () {
    const built = ShellDesignTokens(
      id: 'quiet',
      radii: ShellRadiusScale(base: 21),
    );
    final catalog = ShellThemeCatalog(const [built]);
    final made = catalog.resolve('quiet', surfaces: ShellSurfaces.opaque);
    expect(made.surfaces, ShellSurfaces.opaque);
    final fields = fieldsOf(made)..remove('surfaces');
    expect(fields, fieldsOf(built)..remove('surfaces'));
    expect(
      identical(catalog.resolve('quiet', surfaces: ShellSurfaces.opaque), made),
      isTrue,
    );
    // Its own tokens go first, and Denial's own look is never touched.
    const file = ShellDesignTokens(id: 'quiet');
    expect(
      catalog.resolve('quiet', file: file, surfaces: ShellSurfaces.glass),
      same(file),
    );
    expect(
      catalog.resolve('denial', surfaces: ShellSurfaces.glass),
      same(ShellDesignTokens.denial),
    );
    expect(
      catalog.resolve('apps-only', surfaces: ShellSurfaces.glass).surfaces,
      ShellSurfaces.glass,
    );
  });

  test('a compiled theme written as a file reads back whole', () async {
    const compiled = ShellDesignTokens(
      id: 'quiet',
      surfaces: ShellSurfaces.opaque,
      radii: ShellRadiusScale(base: 21),
    );
    file().writeAsStringSync(
      jsonEncode(ShellThemeFile.fileOf(compiled, name: 'Quiet')),
    );
    expect(fieldsOf((await files.read('quiet'))!), fieldsOf(compiled));
    expect(log, isEmpty);
  });

  test('the folders are the data dirs in order, without relative ones', () {
    List<String> dirs(Map<String, String> environment) =>
        RuntimePaths(environment: environment).shellThemeDirs();
    expect(dirs({'HOME': '/h'}), [
      '/h/.local/share/denial/themes',
      '/usr/local/share/denial/themes',
      '/usr/share/denial/themes',
    ]);
    expect(
      dirs({
        'HOME': '/h',
        'XDG_DATA_HOME': '/data',
        'XDG_DATA_DIRS': '/a:rel:./b::/c:/a',
      }),
      ['/data/denial/themes', '/a/denial/themes', '/c/denial/themes'],
    );
    expect(
      dirs({'HOME': '/h', 'XDG_DATA_HOME': 'rel', 'XDG_DATA_DIRS': '/a'}),
      ['/h/.local/share/denial/themes', '/a/denial/themes'],
    );
  });

  test('the first folder with a file gives the theme', () async {
    file('quiet', system).writeAsStringSync(_file(shell: _base(5)));
    expect((await files.read('quiet'))?.radii.base, 5);
    file().writeAsStringSync(_file(shell: _base(6)));
    expect((await files.read('quiet'))?.radii.base, 6);
    file().deleteSync();
    expect((await files.read('quiet'))?.radii.base, 5);
    file('quiet', system).deleteSync();
    expect(await files.read('quiet'), isNull);
  });

  test('a bad first file does not open the next folder\'s', () async {
    file('quiet', system).writeAsStringSync(_file(shell: _base(5)));
    file().writeAsStringSync('{');
    expect(await files.read('quiet'), isNull);
  });

  test('a file that breaks the envelope is refused and logged once', () async {
    final bad = <String>[
      '',
      '[]',
      '{"format": 1, "id": "quiet", "shell": {}',
      _file(format: 2),
      _file(format: '1'),
      _file(id: 'other'),
      _file(id: null),
      _file(more: {'name': 3}),
      _file(more: {'name': null}),
      _file(shell: 3),
      _file(shell: null),
      _file(shell: {'radii': 3}),
      _file(more: {'pad': 'x' * ShellThemeFile.maximumBytes}),
    ];
    for (final text in bad) {
      log.clear();
      file().writeAsStringSync(text);
      expect(await files.read('quiet'), isNull, reason: text);
      expect(await files.read('quiet'), isNull);
      expect(log, hasLength(1), reason: '$log');
      expect(log.single, contains(file().path));
    }
    log.clear();
    file().writeAsBytesSync([0xff, 0xfe, 0x00]);
    expect(await files.read('quiet'), isNull);
    expect(log, hasLength(1));
  });

  test('whatever goes wrong while reading refuses and keeps the last good '
      'theme', () async {
    String nested(int depth) => '${'[' * depth}${']' * depth}';
    String raw(String shell, [String apps = '{}']) =>
        '{"format":1,"id":"quiet","shell":$shell,"apps":$apps}';
    final bad = {
      'an endless number': raw('{"radii":{"base":1e999}}'),
      'an endless number in an unknown field': raw('{"glow":1e999}'),
      'lists 60000 deep': raw('{"glow":${nested(60000)}}'),
      'lists 60000 deep in a known field': raw('{"radii":${nested(60000)}}'),
    };
    for (final MapEntry(key: name, value: text) in bad.entries) {
      log.clear();
      files = ShellThemeFiles([home.path]);
      file().writeAsStringSync(text);
      expect(await files.read('quiet'), isNull, reason: name);
      expect(await files.read('quiet'), isNull, reason: name);
      expect(log, hasLength(1), reason: name);

      file().writeAsStringSync(_file(shell: _base(6)));
      final good = await files.read('quiet');
      file().writeAsStringSync(text);
      expect(identical(await files.read('quiet'), good), isTrue, reason: name);
      expect(good, isNotNull);
      expect(log, hasLength(2), reason: name);
      expect(log.join().length, lessThan(600), reason: name);
    }
    // The apps' section is not looked at, however wrong.
    log.clear();
    for (final apps in ['1e999', '{"x":${nested(60000)}}']) {
      file().writeAsStringSync(raw('{"radii":{"base":7}}', apps));
      expect((await files.read('quiet'))?.radii.base, 7);
    }
    expect(log, isEmpty);
  });

  test('a byte order mark is refused', () async {
    file().writeAsStringSync('\ufeff${_file()}');
    expect(await files.read('quiet'), isNull);
    expect(log.single, contains('byte order mark'));
  });

  test('a value in a log line is cut to 80 characters', () async {
    final long = 'x' * 5000;
    for (final text in [
      _file(format: long),
      _file(id: long),
      _file(shell: long),
      _file(shell: {'radii': long}),
      _file(
        shell: {
          'radii': {'base': List.filled(5000, 1)},
        },
      ),
      _file(shell: {'fontFamily': 'a\nb'}),
    ]) {
      log.clear();
      file().writeAsStringSync(text);
      expect(await files.read('quiet'), isNull);
      expect(log.single.length, lessThan(300));
      expect(log.single, isNot(contains('\n')));
    }
    expect(log.single, contains('fontFamily'));
    file().writeAsStringSync(_file(shell: {long: 1}));
    log.clear();
    expect(await files.read('quiet'), isNotNull);
    expect(log.single.length, lessThan(300));
  });

  test('only a theme\'s id opens a file, and never denial', () async {
    file('denial').writeAsStringSync(_file(id: 'denial', shell: _base(3)));
    file('Loud').writeAsStringSync(_file(id: 'Loud'));
    for (final id in ['denial', 'Loud', '', '-a', '../themes/quiet', 'a.b']) {
      expect(await files.read(id), isNull, reason: id);
    }
    expect(log, isEmpty);
  });

  test('without a shell section there is no theme file', () async {
    final appsOnly = jsonEncode({'format': 1, 'id': 'quiet', 'apps': {}});
    file('quiet', system).writeAsStringSync(_file(shell: _base(5)));
    file().writeAsStringSync(appsOnly);
    expect(await files.read('quiet'), isNull);
    // Present and empty is Denial's values, under the file's id.
    file().writeAsStringSync(_file());
    final empty = await files.read('quiet');
    expect(empty?.id, 'quiet');
    expect(empty?.radii.base, ShellDesignTokens.denial.radii.base);
    // Taken out of a file in use: as if deleted, with nothing kept.
    file().writeAsStringSync(appsOnly);
    expect(await files.read('quiet'), isNull);
    file().writeAsStringSync('{');
    expect(await files.read('quiet'), isNull);
  });

  test('a wrong or changed apps section changes nothing', () async {
    file().writeAsStringSync(_file(shell: _base(6), more: {'apps': 3}));
    final first = await files.read('quiet');
    expect(first?.radii.base, 6);
    file().writeAsStringSync(
      _file(
        shell: _base(6),
        more: {
          'apps': {'accent': '#nonsense'},
        },
      ),
    );
    expect(identical(await files.read('quiet'), first), isTrue);
    expect(log, isEmpty);
  });

  test(
    'a theme suggests an accent, and that alone changes no tokens',
    () async {
      Map<String, Object?> suggests(Object? value) => {'suggests': value};
      file().writeAsStringSync(
        _file(shell: _base(6), more: suggests({'accent': '#c7b7fa'})),
      );
      final tokens = await files.read('quiet');
      expect(files.accentOf('quiet'), const Color(0xffc7b7fa));
      file().writeAsStringSync(
        _file(shell: _base(6), more: suggests({'accent': '#ffa9bfd8'})),
      );
      expect(identical(await files.read('quiet'), tokens), isTrue);
      expect(files.accentOf('quiet'), const Color(0xffa9bfd8));
      // An alpha has no place in an accent, and a wrong one refuses the file.
      for (final wrong in [
        {'accent': '#80a9bfd8'},
        {'accent': 'mist'},
        '#a9bfd8',
        null,
      ]) {
        file().writeAsStringSync(_file(shell: _base(7), more: suggests(wrong)));
        expect(identical(await files.read('quiet'), tokens), isTrue);
        expect(files.accentOf('quiet'), const Color(0xffa9bfd8));
      }
      expect(log, hasLength(4));
      log.clear();
      file().writeAsStringSync(
        _file(shell: _base(7), more: suggests({'wallpaper': 1})),
      );
      expect((await files.read('quiet'))?.radii.base, 7);
      expect(files.accentOf('quiet'), isNull);
      expect(log.single, contains('suggests.wallpaper'));
      file().deleteSync();
      await files.read('quiet');
      expect(files.accentOf('quiet'), isNull);
    },
  );

  test('the same content gives the same instance', () async {
    file().writeAsStringSync(_file(shell: _base(6)));
    final first = await files.read('quiet');
    expect(identical(await files.read('quiet'), first), isTrue);
    file().writeAsStringSync(_file(shell: _base(6)));
    expect(identical(await files.read('quiet'), first), isTrue);
    file().writeAsStringSync(_file(shell: _base(7)));
    expect(identical(await files.read('quiet'), first), isFalse);
  });

  test('a bad edit keeps the last good theme, logged per version', () async {
    file().writeAsStringSync(_file(shell: _base(6)));
    final good = await files.read('quiet');
    for (final bad in [_file(shell: _base(-1)), '{', '{']) {
      file().writeAsStringSync(bad);
      expect(identical(await files.read('quiet'), good), isTrue);
    }
    expect(log, hasLength(2));
    expect(log.first, contains('shell.radii.base'));
    // Deleted, nothing is kept.
    file().deleteSync();
    expect(await files.read('quiet'), isNull);
    file().writeAsStringSync('{');
    expect(await files.read('quiet'), isNull);
  });

  test('unknown fields make one line for each version', () async {
    file().writeAsStringSync(
      _file(shell: {'glow': 1, ..._base(6)}, more: {'mood': 'calm', 'also': 2}),
    );
    expect((await files.read('quiet'))?.radii.base, 6);
    await files.read('quiet');
    expect(log, hasLength(1));
    expect(
      log.single,
      allOf(contains('shell.glow'), contains('mood'), contains('also')),
    );
  });

  group('live', () {
    late int changes;
    late ShellThemeWatch watch;

    ShellThemeWatch follow(List<String> folders) =>
        watch = ShellThemeWatch(folders, 'quiet', () => changes++);

    /// Waits for a change, then arms again as the shell does.
    Future<void> changed() async {
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (changes == 0) {
        if (DateTime.now().isAfter(deadline)) fail('no change was seen');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
      changes = 0;
      await watch.arm();
    }

    Future<void> quiet() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(changes, 0);
    }

    setUp(() => changes = 0);
    tearDown(() => watch.cancel());

    test('created, written in place, renamed over and deleted', () async {
      await follow([home.path, system.path]).arm();
      file().writeAsStringSync(_file());
      await changed();
      file().writeAsStringSync(_file(shell: _base(6)));
      await changed();
      File('${home.path}/.quiet.tmp')
        ..writeAsStringSync(_file(shell: _base(7)))
        ..renameSync(file().path);
      await changed();
      File('${root.path}/outside')
        ..writeAsStringSync(_file(shell: _base(8)))
        ..renameSync(file().path);
      await changed();
      file().deleteSync();
      await changed();
      file('quiet', system).writeAsStringSync(_file());
      await changed();
      // Someone else's file is none of ours.
      file('other').writeAsStringSync('{}');
      await quiet();
    });

    test('a folder made later, one level at a time or at once', () async {
      final late = Directory('${root.path}/later/share/denial/themes');
      await follow([late.path]).arm();
      Directory('${root.path}/later').createSync();
      await changed();
      late.createSync(recursive: true);
      await changed();
      file('quiet', late).writeAsStringSync(_file());
      await changed();
      // Moved away and made again.
      late.renameSync('${root.path}/gone');
      await changed();
      late.createSync();
      file('quiet', late).writeAsStringSync(_file());
      await changed();
      late.deleteSync(recursive: true);
      await changed();
    });

    test('a symlinked file loads, and pointing it elsewhere is seen', () async {
      final store = Directory('${root.path}/store')..createSync();
      File('${store.path}/a').writeAsStringSync(_file(shell: _base(6)));
      File('${store.path}/b').writeAsStringSync(_file(shell: _base(7)));
      Link(file().path).createSync('${store.path}/a');
      await follow([home.path]).arm();
      expect((await files.read('quiet'))?.radii.base, 6);
      Link('${home.path}/.tmp')
        ..createSync('${store.path}/b')
        ..renameSync(file().path);
      await changed();
      expect((await files.read('quiet'))?.radii.base, 7);
    });

    test('denial/ renamed away and made again', () async {
      file().writeAsStringSync(_file());
      await follow([home.path]).arm();
      for (final away in ['one', 'two']) {
        home.parent.renameSync('${root.path}/$away');
        await changed();
        home.createSync(recursive: true);
        file().writeAsStringSync(_file(shell: _base(6)));
        await changed();
        // The folder made again is the one followed, not the one moved.
        file(
          'quiet',
          Directory('${root.path}/$away/themes'),
        ).writeAsStringSync(_file(shell: _base(7)));
        await quiet();
        file().writeAsStringSync(_file(shell: _base(8)));
        await changed();
      }
      // Away and back between two looks.
      home.parent.renameSync('${root.path}/three');
      home.createSync(recursive: true);
      await changed();
      file().writeAsStringSync(_file(shell: _base(9)));
      await changed();
    });

    test('a link to the themes folder, or above it, turned', () async {
      for (final name in ['a', 'b']) {
        final folder = Directory('${root.path}/$name/themes')
          ..createSync(recursive: true);
        file('quiet', folder).writeAsStringSync(_file());
      }
      final data = Directory('${root.path}/data')..createSync();
      void turn(String link, String target) => Link('${data.path}/.tmp')
        ..createSync(target)
        ..renameSync(link);

      final denial = '${data.path}/denial';
      turn(denial, '${root.path}/a');
      await follow(['$denial/themes']).arm();
      turn(denial, '${root.path}/b');
      await changed();
      file(
        'quiet',
        Directory('${root.path}/b/themes'),
      ).writeAsStringSync(_file(shell: _base(6)));
      await changed();

      watch.cancel();
      Link(denial).deleteSync();
      Directory(denial).createSync();
      final themes = '$denial/themes';
      turn(themes, '${root.path}/a/themes');
      changes = 0;
      await follow([themes]).arm();
      turn(themes, '${root.path}/b/themes');
      await changed();
      file(
        'quiet',
        Directory('${root.path}/b/themes'),
      ).writeAsStringSync(_file(shell: _base(7)));
      await changed();
    });

    test('a folder that cannot be watched is logged once and left', () async {
      file().writeAsStringSync(_file());
      Process.runSync('chmod', ['311', home.path]);
      addTearDown(() => Process.runSync('chmod', ['755', home.path]));
      var looks = 0;
      watch = ShellThemeWatch([home.path], 'quiet', () {
        looks++;
        unawaited(watch.arm());
      });
      await watch.arm();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(looks, lessThanOrEqualTo(1));
      await watch.arm();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(log.where((line) => line.contains(home.path)), hasLength(1));
      // Its parent is still followed: allowed again, it is watched again.
      Process.runSync('chmod', ['755', home.path]);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final before = looks;
      file().writeAsStringSync(_file(shell: _base(6)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(looks, greaterThan(before));
    });

    test('a profile switched above the folder is found by arming', () async {
      for (final (name, base) in [('one', 6), ('two', 7)]) {
        final folder = Directory('${root.path}/$name/denial/themes')
          ..createSync(recursive: true);
        file('quiet', folder).writeAsStringSync(_file(shell: _base(base)));
      }
      final profile = '${root.path}/profile';
      Link(profile).createSync('${root.path}/one');
      final folder = '$profile/denial/themes';
      files = ShellThemeFiles([folder]);
      await follow([folder]).arm();
      expect((await files.read('quiet'))?.radii.base, 6);
      Link('${root.path}/next')
        ..createSync('${root.path}/two')
        ..renameSync(profile);
      await quiet();
      await watch.arm();
      expect((await files.read('quiet'))?.radii.base, 7);
      // And from then on it is the new profile's folder that is followed.
      file(
        'quiet',
        Directory('${root.path}/two/denial/themes'),
      ).writeAsStringSync(_file(shell: _base(8)));
      await changed();
    });
  });
}

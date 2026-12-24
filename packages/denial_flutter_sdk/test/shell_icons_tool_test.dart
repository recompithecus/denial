// The shell's icons follow the theme, all of them: tool/shell_icons.dart has
// nothing left to do in this tree, and does the right thing to a new one.
import 'dart:io';

import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;

import '../tool/shell_icons.dart' as tool;

void main() {
  test('every icon of the shell is the theme\'s to draw', () {
    final repo = Directory('../..').absolute;
    final (:changed, :left) = tool.run(
      Directory(repo.resolveSymbolicLinksSync()),
    );
    expect(
      [...changed.keys, ...left],
      isEmpty,
      reason: 'run: dart packages/denial_flutter_sdk/tool/shell_icons.dart',
    );
  });

  test('a twin is the same glyph and means something else', () {
    for (final (IconData twin, IconData icon, String meaning) in [
      (ShellIcons.nextPage, Icons.chevron_right_rounded, 'next-page'),
      (ShellIcons.powerQuiet, Icons.bedtime_rounded, 'power-quiet'),
      (ShellIcons.reset, Icons.restart_alt_rounded, 'reset'),
      (ShellIcons.restartShell, Icons.refresh_rounded, 'restart-shell'),
    ]) {
      expect(twin.codePoint, icon.codePoint);
      expect(twin.fontFamily, icon.fontFamily);
      expect(twin.fontPackage, icon.fontPackage);
      expect(ShellIconMeanings.of(twin)?.meaning, meaning);
      expect(ShellIconMeanings.of(icon)?.meaning, isNot(meaning));
      expect(ShellIconMeanings.shell, contains(meaning));
    }
  });

  group('in a tree of its own', () {
    late Directory repo;
    const table =
        'packages/denial_flutter_sdk/lib/src/icons/shell_icon_meanings.dart';
    const widget = 'plugins/denial_top_bar/lib/src/bar.dart';

    void write(String name, String source) => File('${repo.path}/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync(source);

    setUp(() {
      repo = Directory.systemTemp.createTempSync('shell-icons-tool-');
      for (final root in tool.roots) {
        Directory('${repo.path}/$root').createSync(recursive: true);
      }
      write(table, "(Icons.close, 'close', false), (Icons.add, 'add', false)");
      void more(String file, String source) {
        final path = File('${repo.path}/$file');
        write(
          file,
          '${path.existsSync() ? path.readAsStringSync() : "import 'package:a/a.dart';\n"}$source\n',
        );
      }

      for (final (:file, :before, :icon, :flag) in tool.removals) {
        more(
          file,
          'final x = ${before}Icons.$icon,${flag ? ' removes: true,' : ''}',
        );
        write(
          table,
          '${File('${repo.path}/$table').readAsStringSync()} (Icons.$icon, )',
        );
      }
      for (final (:file, :words) in tool.removers) {
        more(file, 'final y = $words');
      }
      for (final (:file, :before, :icon, twin: _) in tool.twins) {
        final path = File('${repo.path}/$file');
        final source = path.existsSync()
            ? path.readAsStringSync()
            : "import 'package:a/a.dart';\n";
        write(file, '$source$before Icons.$icon;\n');
        write(
          table,
          '${File('${repo.path}/$table').readAsStringSync()} (Icons.$icon, )',
        );
      }
    });
    tearDown(() => repo.deleteSync(recursive: true));

    /// Runs it, writes what it changed, and gives what it left.
    List<String> apply() {
      final (:changed, :left) = tool.run(repo);
      changed.forEach(write);
      return left;
    }

    String read(String name) => File('${repo.path}/$name').readAsStringSync();

    test('it changes code only, with the import in the library', () {
      write(widget, "import 'package:a/a.dart';\npart 'part.dart';\n");
      write('plugins/denial_top_bar/lib/src/part.dart', '''
part of 'bar.dart';
// Icon( in a comment
final a = [Icon(Icons.close), const Icon(Icons.add), AppIcon(1), b.Icon(2)];
final c = 'Icon( in a string' "\\"Icon(";
''');
      expect(apply(), isEmpty);
      expect(
        read(widget),
        startsWith(
          "import 'package:denial_flutter_sdk/shell_icons.dart';\nimport 'package:a/a.dart';",
        ),
      );
      expect(read('plugins/denial_top_bar/lib/src/part.dart'), '''
part of 'bar.dart';
// Icon( in a comment
final a = [ShellIcon(Icons.close), const ShellIcon(Icons.add), AppIcon(1), b.Icon(2)];
final c = 'Icon( in a string' "\\"Icon(";
''');
      for (final twin in tool.twins) {
        expect(read(twin.file), contains('ShellIcons.${twin.twin}'));
      }
    });

    test('a second run changes nothing, and a merge only what is new', () {
      write(widget, "import 'package:a/a.dart';\nfinal a = Icon(Icons.close);");
      apply();
      expect(tool.run(repo).changed, isEmpty);
      final once = read(widget);
      write(widget, '$once\nfinal b = Icon(Icons.add);');
      expect(tool.run(repo).changed.keys, [widget]);
      expect(apply(), isEmpty);
      expect(read(widget), '$once\nfinal b = ShellIcon(Icons.add);');
    });

    test('the lock and the keyboard keep their own icons', () {
      const keys =
          'plugins/denial_desktop/lib/src/widgets/lock/lock_pin_keys.dart';
      const frame =
          'plugins/denial_desktop/lib/src/widgets/lock/lock_pin_frame.dart';
      write(keys, "import 'package:a/a.dart';\nfinal a = Icon(Icons.close);");
      expect(apply(), isEmpty);
      expect(
        read(keys),
        "import 'package:a/a.dart';\nfinal a = ShellBuiltInIcon(Icons.close);",
      );
      expect(tool.run(repo).changed, isEmpty);
      // One that informs is named, and only as many as that.
      write(frame, 'final a = ShellIcon(Icons.close);');
      expect(apply(), isEmpty);
      write(frame, 'final a = [ShellIcon(Icons.close), ShellIcon(Icons.add)];');
      expect(apply(), [contains('may draw 1')]);
      write(frame, '');
      for (final themed in [
        'ShellIcon(Icons.close)',
        "ShellMeaningIcon('close')",
        'ShellGlyphPlate(icon: Icons.close)',
        'ShellIconScope.of(context)',
      ]) {
        write(keys, 'final a = $themed;');
        expect(apply(), [contains('may draw 0')], reason: themed);
      }
    });

    test('what removes something at one tap keeps its own icon', () {
      expect(apply(), isEmpty);
      for (final (:file, before: _, :icon, :flag) in tool.removals) {
        final source = read(file);
        write(
          file,
          flag
              ? source.replaceFirst(' removes: true,', '')
              : source.replaceFirst('ShellBuiltInIcon(', 'ShellIcon('),
        );
        expect(apply(), [contains('Icons.$icon removes')], reason: file);
        write(file, source);
      }
      for (final (:file, :words) in tool.removers) {
        final source = read(file);
        write(file, source.replaceFirst(words, words.split(' ').first));
        expect(apply(), [contains('no longer says')], reason: file);
        write(file, source);
      }
    });

    test('it says what it cannot do', () {
      write(
        widget,
        "import 'package:a/a.dart';\nfinal a = [ShellGlyphPlate(icon: Icons.zoom_in), b.codePoint];",
      );
      write(tool.twins.first.file, '');
      expect(apply(), [
        contains('no longer stands before'),
        contains('Icons.zoom_in has no meaning'),
        contains('paints a glyph by hand'),
      ]);
    });
  });
}

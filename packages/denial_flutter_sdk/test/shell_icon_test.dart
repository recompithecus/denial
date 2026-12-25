// How ShellIcon draws a theme's icon.
import 'dart:io';

import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/src/icons/shell_line_drawings.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

void main() {
  testWidgets('an icon that points along the text turns with it', (
    tester,
  ) async {
    // A line on the left of each icon.
    final folder = Directory.systemTemp.createTempSync('shell-icon-');
    addTearDown(() => folder.deleteSync(recursive: true));
    for (final MapEntry(key: name, value: paired)
        in ShellIconMeanings.shell.entries) {
      for (final file in [name, if (paired) '$name.on']) {
        File('${folder.path}/icons/$file.svg')
          ..createSync(recursive: true)
          ..writeAsStringSync(
            '<svg viewBox="0 0 24 24"><path d="M4 4v16"/></svg>',
          );
      }
    }
    final read = await tester.runAsync(
      () => ShellIconFamilies().read(folder.path),
    );
    Future<bool> onTheLeft(IconData icon, TextDirection direction) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: ShellIconScope(
            family: read,
            child: Center(
              child: RepaintBoundary(
                child: ShellIcon(
                  icon,
                  size: 24,
                  color: const Color(0xffffffff),
                ),
              ),
            ),
          ),
        ),
      );
      final board = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).last,
      );
      final bytes = await tester.runAsync(
        () async => (await board.toImage()).toByteData(),
      );
      // The line's middle: row 12, four from either side.
      final left = bytes!.getUint8((12 * 24 + 4) * 4 + 3);
      final right = bytes.getUint8((12 * 24 + 19) * 4 + 3);
      expect(left > 0, isNot(right > 0));
      return left > 0;
    }

    final (ltr, rtl) = (TextDirection.ltr, TextDirection.rtl);
    expect(await onTheLeft(Icons.chevron_right_rounded, ltr), isTrue);
    expect(await onTheLeft(Icons.chevron_right_rounded, rtl), isFalse);
    expect(await onTheLeft(Icons.close_rounded, rtl), isTrue);
  });

  testWidgets('a line icon keeps its size in a larger button, as Icon does', (
    tester,
  ) async {
    for (final button in [32.0, 76.0]) {
      await tester.pumpWidget(
        Center(
          child: SizedBox.square(
            dimension: button,
            child: const ShellLineIcon(
              Icons.power_settings_new_rounded,
              size: 32,
              color: Color(0xffffffff),
            ),
          ),
        ),
      );
      final drawn = find.descendant(
        of: find.byType(ShellLineIcon),
        matching: find.byType(CustomPaint),
      );
      expect(tester.getSize(drawn), const Size.square(32));
      expect(
        tester.getCenter(drawn),
        tester.getCenter(find.byType(Center).first),
      );
    }
  });

  test('every line icon is whole and stands for a meaning of the shell', () {
    for (final meaning in shellLineShapes.keys) {
      expect(
        ShellIconMeanings.shell,
        contains(meaning.replaceFirst('.on', '')),
      );
      expect(
        shellLineDrawing(meaning)!.outlines(shellLineStroke),
        isNotEmpty,
        reason: meaning,
      );
    }
  });
}

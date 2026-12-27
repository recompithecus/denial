// ShellGlyphPlate takes an Icons.x and draws the theme's icon for it, on its
// plate and bare, so a new use needs nothing of its own.
import 'dart:io';

import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

void main() {
  testWidgets('a glyph plate draws the theme\'s icon, bare or not', (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync('glyph-plate-');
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
    for (final glyphs in ShellGlyphShape.values) {
      for (final family in [null, read]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ShellTheme(
              data: ShellThemeData(
                tokens: ShellDesignTokens(
                  id: 'test',
                  components: ShellComponentTokens(glyphs: glyphs),
                ),
              ),
              child: ShellIconScope(
                family: family,
                child: const Center(
                  child: ShellGlyphPlate(
                    size: 42,
                    glyph: 21,
                    icon: Icons.lock_rounded,
                    fill: Color(0xff000000),
                    ink: Color(0xffffffff),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          find.byType(Icon),
          family == null ? findsOneWidget : findsNothing,
          reason: '$glyphs',
        );
      }
    }
  });
}

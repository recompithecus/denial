// The desktop's menus are in the font that the user or the theme chose: a
// button's own text style replaces the one its text would inherit.
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MenuItemButton;

import 'support/desk_scenes.dart';
import 'support/surface_scenes.dart';

void main() {
  for (final name in ['app-menu', 'tray-menu']) {
    for (final (family, tokens) in const [
      (null, ShellDesignTokens.denial),
      ('Chosen', ShellDesignTokens(id: 'chosen', fontFamily: 'Chosen')),
    ]) {
      testWidgets('$name in ${family ?? "the system's font"}', (tester) async {
        final (:scene, :size) = deskScenes.firstWhere(
          (place) => place.scene.name == name,
        );
        await pumpSurface(tester, scene, size, tokens);
        final texts = tester.widgetList<RichText>(
          find.descendant(
            of: find.byType(MenuItemButton),
            matching: find.byType(RichText),
          ),
        );
        expect(texts, isNotEmpty);
        for (final text in texts) {
          expect(
            text.text.style?.fontFamily,
            family,
            reason: text.text.toPlainText(),
          );
        }
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      });
    }
  }
}

// Home's menu with the drawer's two switches of this branch: whether the
// keyboard comes with the drawer, and whether its apps have names.
import 'package:denial_desktop/src/launcher/widgets/home_menu.dart';
import 'package:denial_desktop/src/launcher/widgets/home_sheet.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/surface_scenes.dart';

void main() {
  for (final (side, size) in [
    ('portrait', surfacePortrait),
    ('landscape', surfaceLandscape),
  ]) {
    for (final drawer in [true, false]) {
      testWidgets('$side, drawer ${drawer ? 'on' : 'off'}', (tester) async {
        final turned = <String>[];
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        final SurfaceScene scene = (
          name: 'home-menu',
          overrides: () => const [],
          build: (size, props) => HomeSheetScope(
            scroll: scroll,
            physics: const ClampingScrollPhysics(),
            child: HomeMenu(
              drawer: drawer,
              newAppsOnHome: true,
              keyboardOnOpen: false,
              showLabels: true,
              sharedBottomRow: false,
              onDrawer: (_) {},
              onNewAppsOnHome: (_) {},
              onKeyboardOnOpen: (on) => turned.add('keyboard $on'),
              onShowLabels: (on) => turned.add('names $on'),
              onSharedBottomRow: (_) {},
              onOpenWidgets: () {},
            ),
          ),
          then: null,
        );
        await pumpSurface(tester, scene, size, ShellDesignTokens.denial);
        final l10n = tester.element(find.byType(HomeMenu)).l10n;
        for (final title in [
          l10n.homeEditorDrawerKeyboard,
          l10n.homeEditorDrawerNames,
        ]) {
          // A tile draws its words once more in the ink of its on state.
          await tester.tap(find.text(title).first, warnIfMissed: false);
          await tester.pump();
        }
        expect(turned, drawer ? ['keyboard true', 'names false'] : isEmpty);
        expect(tester.takeException(), isNull);
        await settleSurface(tester);
      });
    }
  }
}

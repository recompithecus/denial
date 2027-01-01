// Renders the shell's components under every theme, dark and light, for
// the UI sheet (tools/ui-sheet). Runs only when UI_SHEET_OUT is set.
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contributed_themes.dart';
import 'render_harness.dart';
import 'shell_components.dart';
import 'user_layer.dart';

typedef _Component = ({
  String id,
  Size size,
  Widget Function(ShellThemeData theme) build,
});

final List<_Component> _components = [
  (id: 'quick-tiles', size: const Size(400, 180), build: (_) => quickTiles()),
  (id: 'brightness-bar', size: const Size(400, 110), build: brightnessBar),
  (
    id: 'shade-actions',
    size: const Size(400, 110),
    build: (_) => shadeActions(),
  ),
  (
    id: 'app-menu',
    size: const Size(400, 420),
    build: (_) => appMenu(pointed: true),
  ),
  (
    id: 'app-menu-armed',
    size: const Size(400, 420),
    build: (_) => appMenu(armed: true),
  ),
  (id: 'undo-bar', size: const Size(560, 140), build: (_) => undoBar()),
  (
    id: 'notification',
    size: const Size(400, 200),
    build: (_) => notificationCard(),
  ),
  (
    id: 'notification-desk',
    size: const Size(420, 200),
    build: (_) => notificationCard(mobile: false),
  ),
];

void main() {
  final out = sheetOut;
  setUpAll(() async {
    if (out == null) return;
    goldenFileComparator = SheetComparator('$out/renders');
    await loadSheetFonts();
  });
  tearDownAll(writeRenderIndex);

  final catalog = ShellThemeCatalog(
    contributedThemes.map((theme) => theme.tokens),
  );
  for (final id in catalog.ids) {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      final theme = userLayer(catalog.resolve(id), colors);
      for (final component in _components) {
        final name = '${component.id}--$id--${colors.brightness.name}';
        testWidgets(
          name,
          (tester) => render(
            tester,
            name: name,
            component: component.id,
            theme: theme,
            size: component.size,
            child: component.build(theme),
          ),
          skip: out == null,
        );
      }
    }
  }
}

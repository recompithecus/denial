// The top bar as Denial draws it, against goldens drawn before the bar had a
// second shape: with no theme, or one that picks none, it must stay exactly
// as upstream ships it.
//
// To redraw after a deliberate change: flutter test --update-goldens
// test/top_bar_goldens_test.dart
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_desktop/src/desktop/system_tray_module.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'support/surface_scenes.dart';
import 'support/top_bar_scene.dart';

Future<void> _open(WidgetTester tester, Finder item) async {
  await tester.tap(item);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  final shots = <(String, SurfaceScene, Size, ShellColorScheme)>[
    for (final (suffix, colors) in [
      ('', ShellColorScheme.dark),
      ('-light', ShellColorScheme.light),
    ])
      (
        'top-bar$suffix',
        topBarScene(() => BarFixture(temperature: 61)),
        const Size(1600, 60),
        colors,
      ),
    (
      'top-bar-media',
      topBarScene(
        BarFixture.new,
        then: (tester) => _open(tester, find.byIcon(Icons.music_note_rounded)),
      ),
      const Size(1600, 260),
      ShellColorScheme.dark,
    ),
    (
      'top-bar-tray',
      topBarScene(
        BarFixture.new,
        then: (tester) =>
            _open(tester, find.byKey(systemTrayItemButtonKey('tray0'))),
      ),
      const Size(1600, 260),
      ShellColorScheme.dark,
    ),
  ];
  for (final (name, scene, size, colors) in shots) {
    testWidgets(name, (tester) async {
      await pumpSurface(
        tester,
        scene,
        size,
        ShellDesignTokens.denial,
        colors: colors,
      );
      await expectLater(
        find.byKey(surfaceBoard),
        matchesGoldenFile('goldens/surfaces/denial-$name.png'),
      );
      await settleSurface(tester);
    });
  }
}

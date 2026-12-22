// Home, lock and notifications under each theme, against goldens drawn
// before these surfaces took their values from the theme's tokens: Denial's
// own look must stay exactly as upstream ships it, and the design
// language's values for these surfaces equal Denial's until Simon designs
// them. Test font, so the goldens are the same on every host.
//
// To redraw after a deliberate change: flutter test --update-goldens
// test/surface_goldens_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'support/surface_scenes.dart';

void main() {
  for (final theme in ['denial', 'design-language']) {
    for (final scene in surfaceScenes) {
      for (final (side, size) in [
        ('portrait', surfacePortrait),
        ('landscape', surfaceLandscape),
      ]) {
        final name = '$theme-${scene.name}-$side';
        testWidgets(name, (tester) async {
          await pumpSurface(tester, scene, size, theme);
          await expectLater(
            find.byKey(surfaceBoard),
            matchesGoldenFile('goldens/surfaces/$name.png'),
          );
          await settleSurface(tester);
        });
      }
    }
  }
}

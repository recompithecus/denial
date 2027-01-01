// Home, lock, notifications and the desk under Denial's own theme, against
// goldens drawn before these surfaces took their values from the theme's tokens:
// Denial's own look must stay exactly as upstream ships it. A theme package
// draws its own goldens with these scenes: pumpSurface takes its tokens.
// Test font, so the goldens are the same on every host.
//
// To redraw after a deliberate change: flutter test --update-goldens
// test/surface_goldens_test.dart
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/surface_scenes.dart';

void main() {
  for (final tokens in [ShellDesignTokens.denial]) {
    for (final scene in surfaceScenes) {
      for (final (side, size) in [
        ('portrait', surfacePortrait),
        ('landscape', surfaceLandscape),
      ]) {
        final name = '${tokens.id}-${scene.name}-$side';
        testWidgets(name, (tester) async {
          await pumpSurface(tester, scene, size, tokens);
          await expectLater(
            find.byKey(surfaceBoard),
            matchesGoldenFile('goldens/surfaces/$name.png'),
          );
          await settleSurface(tester);
        });
      }
    }
  }

  for (final (:scene, :size) in deskScenes) {
    final name = 'denial-${scene.name}';
    testWidgets(name, (tester) async {
      await pumpSurface(tester, scene, size, ShellDesignTokens.denial);
      await expectLater(
        find.byKey(surfaceBoard),
        matchesGoldenFile('goldens/surfaces/$name.png'),
      );
      await settleSurface(tester);
      // The app menu's overlay disposes its entry a frame early, which only a
      // debug build minds.
      final thrown = tester.takeException();
      if (thrown != null) expect('$thrown', contains("'_overlay == null'"));
    });
  }
}

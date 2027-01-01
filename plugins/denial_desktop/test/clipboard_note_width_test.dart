// A note in the clipboard's tray is as wide as its text: in a font the user
// or a theme chose, with a line round it or without.
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/flow_scenes.dart';
import 'support/surface_scenes.dart';

void main() {
  for (final (name, tokens) in [
    ('a font', const ShellDesignTokens(id: 'font', fontFamily: 'Chosen')),
    (
      'no lines in flow',
      const ShellDesignTokens(
        id: 'plain',
        states: ShellStateStyle(inFlowOutlines: false, accentFills: false),
      ),
    ),
  ]) {
    testWidgets('a note shows its last word: $name', (tester) async {
      final (:scene, :size) = flowScenes.firstWhere(
        (it) => it.scene.name == 'clipboard',
      );
      await pumpSurface(tester, scene, size, tokens);
      // The one short enough for the test font: the tray's own height ends
      // the longer ones.
      final drawn = tester.renderObject<RenderParagraph>(
        find.text('Dinner at seven'),
      );
      // All its lines, as Text would lay it out with room below.
      final painter = TextPainter(
        text: drawn.text,
        textDirection: drawn.textDirection,
        textScaler: drawn.textScaler,
      )..layout(maxWidth: drawn.constraints.maxWidth);
      expect(painter.height, lessThanOrEqualTo(drawn.size.height + 0.01));
      painter.dispose();
      while (tester.takeException() != null) {}
      await settleSurface(tester);
      while (tester.takeException() != null) {}
    });
  }
}

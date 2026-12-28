// Denial's own bar, drawn as upstream draws it. The strip a theme can ask for
// (ShellTopBarStyle.line) must not change it.
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bar_scene.dart';

void main() {
  for (final (mode, colors) in [
    ('dark', ShellColorScheme.dark),
    ('light', ShellColorScheme.light),
  ]) {
    for (final state in ['rest', 'on', 'many']) {
      testWidgets('$state $mode', (tester) async {
        await pumpBar(
          tester,
          const Size(1920, 60),
          facts: barStates[state]!,
          colors: colors,
        );
        await expectLater(
          find.byKey(barBoard),
          matchesGoldenFile('goldens/denial-$state-$mode.png'),
        );
      });
    }
  }

  testWidgets('left edge', (tester) async {
    await pumpBar(
      tester,
      const Size(260, 1080),
      facts: const BarFacts(media: false, gpus: []),
      side: PanelEdge.left,
      thickness: 240,
    );
    await expectLater(
      find.byKey(barBoard),
      matchesGoldenFile('goldens/denial-left.png'),
    );
  });
}

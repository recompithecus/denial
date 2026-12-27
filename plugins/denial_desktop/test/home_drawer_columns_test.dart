// The app drawer under extreme tile, icon and gap values of a theme: it
// lays out, with columns the screen has room for.
import 'package:denial_desktop/src/launcher/widgets/home_drawer_metrics.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/surface_scenes.dart';

void main() {
  testWidgets('columns fit the width, whatever the theme', (tester) async {
    for (final drawer in const [
      ShellDrawerTokens(icon: 40, tileMaxWidth: 0, columnGap: 0),
      ShellDrawerTokens(icon: 0, tileMaxWidth: 0, columnGap: 0),
      ShellDrawerTokens(icon: 40, tileMaxWidth: 24, columnGap: 0),
      ShellDrawerTokens(icon: 40, tileMaxWidth: 88, minColumns: 1000),
      ShellDrawerTokens(icon: 40, tileMaxWidth: 88, columnGap: 10000),
      ShellDrawerTokens(icon: 40, tileMaxWidth: 10000, minColumns: 1),
    ]) {
      final tokens = ShellDesignTokens(
        id: 'drawer-test',
        home: ShellHomeTokens(drawer: drawer),
      );
      final thrown = <String>[];
      final before = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = '${details.exception}';
        if (!text.contains('AssetManifest') && !text.contains('overflowed')) {
          thrown.add(text.split('\n').first);
        }
      };
      late HomeDrawerMetrics metrics;
      try {
        await pumpSurface(
          tester,
          surfaceScenes.firstWhere((scene) => scene.name == 'drawer'),
          surfacePortrait,
          tokens,
        );
        await settleSurface(tester);
        await tester.pumpWidget(
          ShellTheme(
            data: surfaceTheme(tokens),
            child: Builder(
              builder: (context) {
                metrics = HomeDrawerMetrics.of(context);
                return const SizedBox();
              },
            ),
          ),
        );
      } finally {
        FlutterError.onError = before;
      }
      final what =
          'icon ${drawer.icon}, tile ${drawer.tileMaxWidth}, '
          'gap ${drawer.columnGap}, at least ${drawer.minColumns}';
      expect(thrown, isEmpty, reason: what);
      final columns = metrics.columnsFor(496, 4);
      expect(columns, inInclusiveRange(1, 20), reason: what);
      expect(
        columns == 1 || columns * 24 + (columns - 1) * metrics.columnGap <= 496,
        isTrue,
        reason: what,
      );
    }
  });
}

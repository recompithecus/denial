import 'dart:math' as math;

import 'package:denial_desktop/src/widgets/shade/plugin_quick_tile.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show CircularProgressIndicator, Icons;

Future<void> showTile(
  WidgetTester tester,
  QuickTileState state, {
  ShellThemeData theme = const ShellThemeData(),
  VoidCallback? tap,
  VoidCallback? hold,
}) async {
  await tester.pumpWidget(
    DenialLocalizationScope(
      locale: const Locale('en'),
      child: ShellTheme(
        data: theme,
        child: Center(
          child: SizedBox(
            width: 84,
            height: 62,
            child: PluginQuickTile(
              state: state,
              onTap: tap ?? () {},
              onLongPress: hold,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final (title, message) in [
    ('Builds', 'Blocked'),
    ('Quota', 'Refill expires soon'),
  ]) {
    for (final active in [false, true]) {
      testWidgets('$title: warning, active=$active', (tester) async {
        var taps = 0;
        var holds = 0;
        for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
          for (final theme in [
            ShellThemeData(colors: colors),
            ShellThemeData(colors: colors, accent: const Color(0xff101025)),
            ShellThemeData(colors: colors, accent: const Color(0xffffffaa)),
          ]) {
            await showTile(
              tester,
              QuickTileState(
                icon: Icons.construction_rounded,
                title: title,
                subtitle: 'Details',
                active: active,
                status: QuickTileStatus.warning(message),
              ),
              theme: theme,
              tap: () => taps++,
              hold: () => holds++,
            );
            final tile = find.byType(QuickTile);
            expect(
              tester.getSemantics(tile).label,
              '$title, Details, $message',
            );
            expect(tester.widget<QuickTile>(tile).active, active);
            final mark = find.byIcon(Icons.warning_amber_rounded);
            final ink = tester.widget<Icon>(mark).color!;
            final fill = active
                ? theme.accentPalette.primary
                : Color.alphaBlend(
                    theme.cardColor(colors.tileOff),
                    colors.background,
                  );
            expect(contrast(ink, fill), greaterThanOrEqualTo(3));
            expect(find.byIcon(Icons.construction_rounded), findsWidgets);
            await tester.tapAt(tester.getCenter(mark));
            await tester.longPressAt(tester.getCenter(mark));
          }
        }
        expect(taps, 6);
        expect(holds, 6);
      });
    }
  }

  testWidgets('busy disabled tile keeps its hold and reads a status once', (
    tester,
  ) async {
    var holds = 0;
    await showTile(
      tester,
      const QuickTileState(
        icon: Icons.construction_rounded,
        title: 'Quota',
        subtitle: 'Refill available',
        status: QuickTileStatus.info('Refill available'),
        enabled: false,
        busy: true,
      ),
      tap: () => fail('Disabled'),
      hold: () => holds++,
    );
    final tile = find.byType(QuickTile);
    expect(tester.getSemantics(tile).label, 'Quota, Refill available');
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    await tester.tap(tile);
    await tester.longPress(tile);
    expect(holds, 1);
    await showTile(
      tester,
      const QuickTileState(icon: Icons.construction_rounded, title: 'Quota'),
    );
    expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
    expect(tester.getSemantics(tile).label, 'Quota');
    expect(tester.widget<QuickTile>(tile).semanticLabel, isNull);
  });
}

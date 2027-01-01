import 'dart:ui' show Tristate;

import 'package:denial_desktop/src/widgets/shade/plugin_quick_tile.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// A plugin's tile names what waits for the user; the host picks the colour
// from the theme, and on and off stay what they were.

class _Tile implements ShellQuickTile {
  const _Tile(this.tint, {this.active = false});

  final QuickTileTint tint;
  final bool active;

  @override
  String get id => 'test.tint';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) => QuickTileState(
    icon: const IconData(0xe1b0),
    title: 'Quota',
    subtitle: '2 refills',
    active: active,
    tint: tint,
  );

  @override
  void activate(WidgetRef ref) {}
}

const _accent = Color(0xffd0bcff);

const _theme = ShellThemeData(panelOpacity: 1, accent: _accent);

/// The colour the tile's glyph is drawn in, in the state it shows.
Future<Color?> _glyph(WidgetTester tester, _Tile tile) async {
  await tester.pumpWidget(
    ProviderScope(
      child: DenialLocalizationScope(
        locale: const Locale('en'),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ShellTheme(
            data: _theme,
            child: Center(
              child: SizedBox.square(
                dimension: 96,
                child: Consumer(
                  builder: (context, ref, _) => PluginQuickTile(
                    state: tile.watch(context, ref),
                    onTap: () => tile.activate(ref),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // Both states are in the tree: the off layer lies under the lit one.
  final colour = tester
      .widgetList<Icon>(find.byType(Icon))
      .elementAt(tile.active ? 1 : 0)
      .color;
  await tester.pumpWidget(const SizedBox.shrink());
  return colour;
}

void main() {
  testWidgets('an off tile takes the theme colour', (tester) async {
    expect(
      await _glyph(tester, const _Tile(QuickTileTint.none)),
      _theme.colors.panelText,
    );
    expect(
      await _glyph(tester, const _Tile(QuickTileTint.plain)),
      _theme.colors.panelText,
    );
    expect(await _glyph(tester, const _Tile(QuickTileTint.accent)), _accent);
    expect(
      await _glyph(tester, const _Tile(QuickTileTint.warning)),
      _theme.colors.performanceWarning,
    );
  });

  testWidgets('a lit tile keeps its ink on the accent', (tester) async {
    for (final tint in QuickTileTint.values) {
      expect(
        await _glyph(tester, _Tile(tint, active: true)),
        _theme.accentPalette.onPrimary,
      );
    }
  });

  testWidgets('a tint does not say that the tile is on', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        child: DenialLocalizationScope(
          locale: const Locale('en'),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ShellTheme(
              data: _theme,
              child: Center(
                child: SizedBox.square(
                  dimension: 96,
                  child: Consumer(
                    builder: (context, ref, _) {
                      const tile = _Tile(QuickTileTint.warning);
                      return PluginQuickTile(
                        state: tile.watch(context, ref),
                        onTap: () => tile.activate(ref),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final data = tester
        .getSemantics(find.bySemanticsLabel(RegExp('Quota.*2 refills')))
        .getSemanticsData();
    expect(data.flagsCollection.isToggled, Tristate.isFalse);
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

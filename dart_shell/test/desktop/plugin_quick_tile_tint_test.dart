import 'dart:ui' show Tristate;

import 'package:denial_desktop/src/widgets/shade/plugin_quick_tile.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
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

ShellThemeData _theme({bool accentFills = true}) => ShellThemeData(
  panelOpacity: 1,
  accent: _accent,
  tokens: accentFills
      ? ShellDesignTokens.denial
      : const ShellDesignTokens(
          id: 'quiet',
          states: ShellStateStyle(accentFills: false, opaqueTiers: true),
        ),
);

/// The colour the tile's glyph is drawn in, in the state it shows.
Future<Color?> _glyph(
  WidgetTester tester,
  _Tile tile,
  ShellThemeData theme,
) async {
  await tester.pumpWidget(
    ProviderScope(
      child: DenialLocalizationScope(
        locale: const Locale('en'),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ShellTheme(
            data: theme,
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
      .widgetList<ShellIcon>(find.byType(ShellIcon))
      .elementAt(tile.active ? 1 : 0)
      .color;
  await tester.pumpWidget(const SizedBox.shrink());
  return colour;
}

void main() {
  for (final accentFills in [true, false]) {
    final theme = _theme(accentFills: accentFills);
    final named = accentFills ? 'accent fills' : 'quiet fills';

    testWidgets('an off tile takes the theme colour, $named', (tester) async {
      final plain = await _glyph(
        tester,
        const _Tile(QuickTileTint.none),
        theme,
      );
      expect(
        plain,
        theme.inkOn(theme.colors.panelText, [
          theme.panelColor(theme.colors.panelBackground),
        ]),
      );
      expect(
        await _glyph(tester, const _Tile(QuickTileTint.accent), theme),
        theme.accentInk,
      );
      expect(
        await _glyph(tester, const _Tile(QuickTileTint.warning), theme),
        theme.colors.performanceWarning,
      );
    });
  }

  testWidgets('a lit tile keeps the colour where its fill lets it', (
    tester,
  ) async {
    final quiet = _theme(accentFills: false);
    expect(
      await _glyph(
        tester,
        const _Tile(QuickTileTint.warning, active: true),
        quiet,
      ),
      quiet.colors.performanceWarning,
    );
    // The accent on an accent fill would hide the glyph.
    final filled = _theme();
    expect(
      await _glyph(
        tester,
        const _Tile(QuickTileTint.accent, active: true),
        filled,
      ),
      filled.onAction,
    );
  });

  testWidgets('a plain glyph stays plain when the tile is lit', (tester) async {
    final quiet = _theme(accentFills: false);
    Future<Color?> lit(QuickTileTint tint, ShellThemeData theme) =>
        _glyph(tester, _Tile(tint, active: true), theme);
    expect(await lit(QuickTileTint.plain, quiet), quiet.colors.panelText);
    // Without it the theme marks what is on, as before.
    expect(await lit(QuickTileTint.none, quiet), quiet.accentInk);
    final filled = _theme();
    expect(await lit(QuickTileTint.plain, filled), filled.onAction);
    expect(
      await _glyph(tester, const _Tile(QuickTileTint.plain), quiet),
      await _glyph(tester, const _Tile(QuickTileTint.none), quiet),
    );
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
              data: _theme(),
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

// An ink that says what is wrong is judged where it is painted: over the
// fill it stands on, tint and all, with its own alpha.
import 'dart:io';

import 'package:denial_desktop/src/desktop/system_tray_laid_out.dart';
import 'package:denial_desktop/src/wallpaper/widgets/wallpaper_search_controls.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart' show ShellMediaColors;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/osk_board.dart' show tokensOf;
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _phone = Size(608, 1344);

ShellDesignTokens _dark(Map<String, String> colors) => tokensOf({
  'colors': {'dark': colors, 'light': <String, Object?>{}},
});

Future<void> _pump(
  WidgetTester tester,
  SurfaceScene scene,
  ShellDesignTokens tokens,
) => pumpSurface(tester, scene, _phone, tokens, colors: tokens.colors.dark);

SurfaceScene _alone(Widget child) => (
  name: 'alone',
  overrides: () => const [],
  build: (size, props) => Center(child: child),
  then: null,
);

/// The inks this rule decides, and what lies under each, lowest first.
List<(String, Color, List<Color>)> _uses(ShellThemeData theme) {
  final colors = theme.colors;
  final bad = colors.performanceBad;
  final warning = colors.performanceWarning.withValues(alpha: 0.10);
  final panel = theme.panelColor(colors.panelBackground);
  final low = theme.panelColor(colors.panelBackgroundBottom);
  final states = theme.tokens.states;
  Color tint(double alpha) => bad.withValues(alpha: alpha);
  return [
    ('armed', ShellMediaColors.contrastLight, [panel, bad]),
    ('power off', bad, [panel, tint(0.18)]),
    ('confirm', bad, [colors.surfaceContainerHigh, tint(0.15)]),
    ('desk lock', bad, [panel, tint(0.14)]),
    ('phone lock', bad, [colors.surfaceContainerLow]),
    ('setup mark', bad, [colors.background, tint(0.16)]),
    ('setup words', colors.textPrimary, [colors.background, tint(0.16)]),
    ('wallpaper mark', colors.performanceWarning, [low, warning]),
    ('wallpaper words', colors.textSecondary, [low, warning]),
    ('wallpaper retry', colors.performanceWarning, [low, warning, warning]),
    for (final over in [
      theme.accentPalette.subtle,
      colors.panelText.withValues(alpha: states.hover),
      colors.panelText.withValues(alpha: states.veil),
    ])
      ('menu', bad, [colors.panelBackgroundBottom, over]),
  ];
}

void main() {
  test('every ink of Denial\'s own can be read where it stands, and stays', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      final theme = surfaceTheme(ShellDesignTokens.denial, colors: colors);
      for (final (name, own, fills) in _uses(theme)) {
        expect(
          shellInkOn(own, fills),
          own,
          reason: '$name, ${colors.brightness.name}',
        );
      }
    }
  });

  testWidgets('the phone\'s wrong password keeps its ink on its own sheet', (
    tester,
  ) async {
    // Readable on the sheet, and not on the desk's tinted notice.
    final tokens = _dark({
      'panelBackground': '#343a45',
      'performanceBad': '#848484',
    });
    final colors = tokens.colors.dark;
    final desk = surfaceTheme(tokens, colors: colors);
    expect(
      desk.badOnTint(0.14, colors.panelBackground),
      isNot(colors.performanceBad),
    );
    await _pump(
      tester,
      pinScene(password: true, wrong: 'Wrong password'),
      tokens,
    );
    final said = tester.widget<Text>(find.text('Wrong password'));
    expect(said.style!.color, colors.performanceBad);
    expect(
      shellDrawnContrast(said.style!.color!, colors.surfaceContainerLow),
      greaterThanOrEqualTo(3),
    );
    while (tester.takeException() != null) {}
    await settleSurface(tester);
    while (tester.takeException() != null) {}
  });

  testWidgets('a menu\'s dangerous entry is read under a pointer', (
    tester,
  ) async {
    final tokens = _dark({
      'panelBackgroundBottom': '#343a45',
      'performanceBad': '#848484',
    });
    late ButtonStyle style;
    await _pump(
      tester,
      _alone(
        Builder(
          builder: (context) {
            style = laidOutTrayEntryStyle(
              context,
              destructive: true,
              shape: const RoundedRectangleBorder(),
            );
            return const SizedBox();
          },
        ),
      ),
      tokens,
    );
    final colors = tokens.colors.dark;
    for (final state in [
      <WidgetState>{},
      {WidgetState.hovered},
      {WidgetState.focused},
      {WidgetState.pressed},
    ]) {
      final row = Color.alphaBlend(
        style.backgroundColor!.resolve(state)!,
        colors.panelBackgroundBottom,
      );
      expect(
        shellDrawnContrast(style.foregroundColor!.resolve(state)!, row),
        greaterThanOrEqualTo(3),
        reason: '$state',
      );
    }
    await settleSurface(tester);
  });

  testWidgets('a menu entry is read where a theme fills it with its ink', (
    tester,
  ) async {
    final tokens = tokensOf({
      'states': {'veil': 1, 'hover': 1, 'accentFills': false},
    });
    final colors = tokens.colors.dark;
    for (final destructive in [false, true]) {
      late ButtonStyle style;
      await _pump(
        tester,
        _alone(
          Builder(
            builder: (context) {
              style = laidOutTrayEntryStyle(
                context,
                destructive: destructive,
                shape: const RoundedRectangleBorder(),
              );
              return const SizedBox();
            },
          ),
        ),
        tokens,
      );
      for (final state in [WidgetState.hovered, WidgetState.pressed]) {
        final row = Color.alphaBlend(
          style.backgroundColor!.resolve({state})!,
          colors.panelBackgroundBottom,
        );
        for (final ink in [style.foregroundColor!, style.iconColor!]) {
          expect(
            shellDrawnContrast(ink.resolve({state})!, row),
            greaterThanOrEqualTo(3),
            reason: '$state, destructive: $destructive',
          );
        }
      }
    }
    await settleSurface(tester);
  });

  testWidgets('the wallpaper picker\'s warning is read on its tint', (
    tester,
  ) async {
    final tokens = _dark({
      'panelBackgroundBottom': '#343a45',
      'performanceWarning': '#848484',
      'textSecondary': '#848484',
    });
    final colors = tokens.colors.dark;
    await _pump(
      tester,
      _alone(
        WallpaperNetworkWarning(
          onRetry: () {},
          surface: colors.panelBackgroundBottom,
        ),
      ),
      tokens,
    );
    final tint = colors.performanceWarning.withValues(alpha: 0.10);
    final island = Color.alphaBlend(tint, colors.panelBackgroundBottom);
    final inks = [
      for (final icon in tester.widgetList<ShellIcon>(find.byType(ShellIcon)))
        icon.color!,
      tester.widget<Text>(find.byType(Text)).style!.color!,
    ];
    expect(inks, hasLength(3));
    for (final (index, ink) in inks.indexed) {
      // The second is on the button's disc.
      final under = index == 1 ? Color.alphaBlend(tint, island) : island;
      expect(shellDrawnContrast(ink, under), greaterThanOrEqualTo(3));
    }
    await settleSurface(tester);
  });

  test('a tint of a status colour is named here, with what stands on it', () {
    // An ink on such a tint goes through shellInkOn or badOnTint. These tint
    // it so, or only draw a line, a flash or a chart with it.
    const known = {
      'features/setup/first_user_setup_layer.dart',
      'wallpaper/widgets/wallpaper_search_controls.dart',
      'widgets/desktop_window_close_animation.dart',
      'widgets/frame_timing_shell_chart.dart',
      'widgets/lock/lock_authentication_panels.dart',
      'widgets/session/mobile_power_menu.dart',
      'widgets/session/power_session_surface.dart',
    };
    final tint = RegExp(
      r'(performance(Bad|Warning|Good)|\bwarning)\s*\.withValues\(',
    );
    final found = {
      for (final file in Directory('lib/src').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            tint.hasMatch(file.readAsStringSync()))
          file.path.substring('lib/src/'.length),
    };
    expect(found, known);
  });
}

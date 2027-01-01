import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _floor = ShellAccentRule(contrast: 4.5);
const _dark = ShellColorScheme.dark;
const _light = ShellColorScheme.light;

Color _tier2(ShellColorScheme colors) =>
    colors.surfaceContainerHighest.withValues(alpha: 1);

void main() {
  test("Denial's rule keeps the chosen colour and black-or-white ink", () {
    const chosen = Color(0xff3355aa);
    expect(ShellAccentRule.denial.accent(chosen, _dark), chosen);
    expect(ShellAccentRule.denial.onAccent(chosen, _dark), isNull);
    final theme = const ShellThemeData(accent: chosen);
    expect(theme.accent, chosen);
    expect(theme.accentPalette.onPrimary, const Color(0xffffffff));
  });

  test('a colour over the floor stays; its knob is a deep tone of it', () {
    const chosen = Color(0xffd0bcff);
    final accent = _floor.accent(chosen, _dark);
    expect(accent, chosen);
    expect(shellContrast(accent, _tier2(_dark)), closeTo(6.7, 0.1));
    final knob = _floor.onAccent(accent, _dark)!;
    expect(shellContrast(knob, accent), greaterThanOrEqualTo(4.5));
    expect(HSLColor.fromColor(knob).lightness, lessThanOrEqualTo(0.2 + 1e-9));
  });

  test(
    'a colour under the floor keeps its hue and is lifted until it passes',
    () {
      const chosen = Color(0xff3355aa);
      expect(shellContrast(chosen, _tier2(_dark)), lessThan(4.5));
      final accent = _floor.accent(chosen, _dark);
      expect(shellContrast(accent, _tier2(_dark)), greaterThanOrEqualTo(4.5));
      expect(
        HSLColor.fromColor(accent).hue,
        closeTo(HSLColor.fromColor(chosen).hue, 1),
      );
      expect(
        HSLColor.fromColor(accent).lightness,
        greaterThan(HSLColor.fromColor(chosen).lightness),
      );
    },
  );

  test('on a light scheme the accent is a deep tone with white on it', () {
    final accent = _floor.accent(const Color(0xffd0bcff), _light);
    expect(shellContrast(accent, _tier2(_light)), greaterThanOrEqualTo(4.5));
    expect(_floor.onAccent(accent, _light), const Color(0xffffffff));
  });

  test("every preset, today's and the muted six, passes the floor", () {
    const presets = <int>[
      // Today's (Settings): Lavender, Blue, Teal, Green, Amber, Rose.
      0xffd0bcff, 0xff8ab4f8, 0xff5ec4c0, 0xff8fd9a8, 0xfff2b35e, 0xfff28aa8,
      // The muted six: Lavender, Mist, Sage, Sand, Clay, Rose.
      0xffc7b7fa, 0xffa9bfd8, 0xffa9c8a2, 0xffd8c39c, 0xffe0ad9f, 0xffe2adc6,
    ];
    for (final value in presets) {
      final chosen = Color(value);
      // Each passes as it is: the rule never has to move it.
      expect(_floor.accent(chosen, _dark), chosen, reason: '$chosen');
      final knob = _floor.onAccent(chosen, _dark)!;
      expect(shellContrast(knob, chosen), greaterThanOrEqualTo(4.5));
    }
  });

  test('a theme with a floor paints with the lifted accent', () {
    const theme = ShellThemeData(
      accent: Color(0xff3355aa),
      tokens: ShellDesignTokens(id: 'floored', accent: _floor),
    );
    expect(
      shellContrast(theme.accent, _tier2(_dark)),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      shellContrast(theme.accentPalette.onPrimary, theme.accent),
      greaterThanOrEqualTo(4.5),
    );
  });
}

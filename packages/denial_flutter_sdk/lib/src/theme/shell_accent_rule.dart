import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'shell_color_scheme.dart';
import 'tokens.dart' show ShellMediaColors;

/// How a theme turns the user's chosen colour into the accent it paints
/// with, and the ink drawn on the accent.
@immutable
class ShellAccentRule {
  const ShellAccentRule({this.contrast = 0});

  /// Denial's: the chosen colour as it is.
  static const ShellAccentRule denial = ShellAccentRule();

  /// The least contrast the accent keeps against the upper surface tier,
  /// the lightest surface it sits on, and the ink keeps against the accent.
  /// A colour under it keeps its hue and moves in tone until it passes:
  /// lighter on a dark scheme, darker on a light one. Zero keeps the chosen
  /// colour and Denial's black-or-white ink.
  final double contrast;

  bool get keepsChosen => contrast <= 0;

  /// The accent for [chosen] on [colors].
  Color accent(Color chosen, ShellColorScheme colors) {
    final solid = chosen.withValues(alpha: 1);
    if (keepsChosen) return solid;
    final tier2 = colors.surfaceContainerHighest.withValues(alpha: 1);
    if (colors.brightness == Brightness.dark) {
      return _meet(solid, tier2, contrast, lighter: true);
    }
    final hsl = HSLColor.fromColor(solid);
    final deep = hsl
        .withSaturation(math.min(hsl.saturation, 0.30))
        .withLightness(0.45)
        .toColor();
    return _meet(deep, tier2, contrast, lighter: false);
  }

  /// The ink on [accent], such as a switch's knob while on; null keeps
  /// Denial's black or white.
  Color? onAccent(Color accent, ShellColorScheme colors) {
    if (keepsChosen) return null;
    if (colors.brightness == Brightness.light) {
      return const Color(0xffffffff);
    }
    final hsl = HSLColor.fromColor(accent);
    final deep = hsl
        .withSaturation(math.min(hsl.saturation, 0.55))
        .withLightness(0.20)
        .toColor();
    return _meet(deep, accent, contrast, lighter: false);
  }

  @override
  bool operator ==(Object other) =>
      other is ShellAccentRule && other.contrast == contrast;

  @override
  int get hashCode => contrast.hashCode;
}

/// WCAG contrast ratio of two opaque colours.
double shellContrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  final lighter = math.max(x, y);
  final darker = math.min(x, y);
  return (lighter + 0.05) / (darker + 0.05);
}

/// The contrast of [ink] as it is drawn on the opaque [surface]: what
/// shows through a translucent ink counts.
double shellDrawnContrast(Color ink, Color surface) =>
    shellContrast(Color.alphaBlend(ink, surface), surface);

/// The ink for something painted over [fills], the lowest first: [own] while
/// it reaches 3:1 as drawn there, else the stronger of white and black.
///
/// Name the fills as they are painted, tints and all. A theme file's inks
/// are checked on its plain surfaces, and a tint, a veil or a fill in a
/// status colour is none of those. The lowest counts as opaque: what shows
/// through it is the wallpaper's, which no theme knows.
Color shellInkOn(Color own, List<Color> fills) {
  final surface = fills
      .skip(1)
      .fold(
        fills.first.withValues(alpha: 1),
        (under, fill) => Color.alphaBlend(fill, under),
      );
  if (shellDrawnContrast(own, surface) >= 3) return own;
  const white = ShellMediaColors.contrastLight;
  const black = ShellMediaColors.darkness;
  return shellContrast(white, surface) >= shellContrast(black, surface)
      ? white
      : black;
}

/// [color] moved in lightness, hue and saturation kept, until it reaches
/// [floor] against [background].
Color _meet(
  Color color,
  Color background,
  double floor, {
  required bool lighter,
}) {
  if (shellContrast(color, background) >= floor) return color;
  final hsl = HSLColor.fromColor(color);
  for (var step = 1; step <= 100; step++) {
    final lightness = (hsl.lightness + (lighter ? step : -step) / 100)
        .clamp(0.0, 1.0)
        .toDouble();
    final moved = hsl.withLightness(lightness).toColor();
    if (shellContrast(moved, background) >= floor) return moved;
  }
  return lighter ? const Color(0xffffffff) : const Color(0xff000000);
}

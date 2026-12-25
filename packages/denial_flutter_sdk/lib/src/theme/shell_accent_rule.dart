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
/// it reaches [least] to one as drawn there, else the stronger of white and black.
///
/// Name the fills as they are painted, tints and all. A theme file's inks
/// are checked on its plain surfaces, and a tint, a veil or a fill in a
/// status colour is none of those. The lowest counts as opaque: what shows
/// through it is the wallpaper's, which no theme knows.
Color shellInkOn(Color own, List<Color> fills, {double least = 3}) {
  final surface = fills
      .skip(1)
      .fold(
        fills.first.withValues(alpha: 1),
        (under, fill) => Color.alphaBlend(fill, under),
      );
  if (shellDrawnContrast(own, surface) >= least) return own;
  const white = ShellMediaColors.contrastLight;
  const black = ShellMediaColors.darkness;
  return shellContrast(white, surface) >= shellContrast(black, surface)
      ? white
      : black;
}

/// [tint] at the most of its alpha that leaves each of [inks] at 3:1 over it
/// on [surface]: for a fill that lies under what other widgets draw, whose
/// ink it cannot choose. An ink that is fainter without it does not count.
Color shellTintUnder(Color tint, List<Color> inks, Color surface) {
  final ground = surface.withValues(alpha: 1);
  final read = [
    for (final ink in inks)
      if (shellDrawnContrast(ink, ground) >= 3) ink,
  ];
  for (var alpha = tint.a; alpha > 0; alpha -= 0.02) {
    final drawn = tint.withValues(alpha: alpha);
    final fill = Color.alphaBlend(drawn, ground);
    if (read.every((ink) => shellDrawnContrast(ink, fill) >= 3)) return drawn;
  }
  return tint.withValues(alpha: 0);
}

/// [ink] at [share] of its strength, while it can be read so on each of
/// [grounds], the opaque colours it is drawn on; else whole, and the
/// stronger of white and black where that is lost too. For what a theme or
/// the shell draws fainter than the ink it was checked in.
Color shellFadedInk(
  Color ink,
  double share,
  List<Color> grounds, {
  double least = 3,
}) {
  bool read(Color ink) =>
      grounds.every((ground) => shellDrawnContrast(ink, ground) >= least);
  final faded = ink.withValues(alpha: ink.a * share);
  if (read(faded)) return faded;
  return read(ink) ? ink : _strongest(grounds);
}

/// How the one chosen, or the one that is on, is drawn.
typedef ShellMark = ({Color fill, Color ink});

/// The mark of the one chosen, or the one that is on, over [ground]: [own]
/// with [ink] on it where it is 1.14:1 from the ground, and from [off], its
/// fill while it is off, and the ink 3:1 from it. A theme may set a veil to
/// nothing, or the fill to the ground's own colour, and no share of an ink
/// says how far it is from the ground. All of these are compared as they are
/// painted: an ink that lets its fill through is another colour than it says.
/// Then:
///
/// * nothing more, where the ink can be told from the one it has at [rest];
/// * a veil of the ink, as light as is 1.2:1 from both;
/// * and where none leaves the ink at 3:1, the two change places: the ink is
///   the fill, and the ground's colour is written on it.
ShellMark shellMarkOn(
  Color own, {
  required Color ground,
  required Color ink,
  Color? off,
  Color? rest,
}) {
  final under = ground.withValues(alpha: 1);
  final beside = off == null ? under : Color.alphaBlend(off, under);
  bool read(Color fill) =>
      shellDrawnContrast(ink, Color.alphaBlend(fill, under)) >= 3;
  bool shows(Color fill, double least) {
    final drawn = Color.alphaBlend(fill, under);
    return shellContrast(drawn, under) >= least &&
        shellContrast(drawn, beside) >= least &&
        read(fill);
  }

  if (shows(own, 1.14)) return (fill: own, ink: ink);
  final whole = Color.alphaBlend(ink, under);
  final lit = Color.alphaBlend(ink, Color.alphaBlend(own, under));
  if (rest != null &&
      _apart(lit, Color.alphaBlend(rest, beside)) &&
      read(own)) {
    return (fill: own, ink: ink);
  }
  for (var share = 0.16; share < 0.6; share += 0.02) {
    final veil = ink.withValues(alpha: share);
    if (shows(veil, 1.2)) return (fill: veil, ink: ink);
  }
  return (
    fill: shellContrast(whole, under) >= 3 ? whole : _strongest([under]),
    ink: under,
  );
}

/// Whether two opaque colours, inks as they are painted, can be told from
/// each other, in tone or in hue: an accent beside a grey as light as it is.
bool _apart(Color a, Color b) =>
    (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs() >= 0.2;

/// Whether each of [inks] can be read all the way from [top] to [bottom]: one
/// that is read on both may still be the colour of the middle.
bool shellReadAcross(Color top, Color bottom, Iterable<Color> inks) {
  for (var at = 0; at <= 8; at++) {
    final ground = Color.lerp(top, bottom, at / 8)!.withValues(alpha: 1);
    if (inks.any((ink) => shellDrawnContrast(ink, ground) < 3)) return false;
  }
  return true;
}

/// White or black, the one with the more contrast on the worst of
/// [grounds].
Color _strongest(List<Color> grounds) {
  double worst(Color ink) => grounds.fold(
    21,
    (least, ground) => math.min(least, shellContrast(ink, ground)),
  );
  const white = ShellMediaColors.contrastLight;
  const black = ShellMediaColors.darkness;
  return worst(white) >= worst(black) ? white : black;
}

/// What [colors]' surfaces look like where they are painted: each whole,
/// and over each other as see-through as it is, or as [card] draws it. The
/// lowest counts as opaque: behind it is the wallpaper, which no theme knows.
List<Color> shellGrounds(
  ShellColorScheme colors, {
  Color Function(Color surface)? card,
}) {
  final whole = {
    for (final surface in colors.textSurfaces.values)
      surface.withValues(alpha: 1),
  };
  final over = {
    for (final surface in colors.textSurfaces.values) ...[
      if (surface.a < 1) surface,
      if (card?.call(surface) case final drawn? when drawn.a < 1) drawn,
    ],
  };
  return {
    ...whole,
    for (final surface in over)
      for (final under in whole) Color.alphaBlend(surface, under),
  }.toList();
}

/// [own] as an ink, for a cursor, a glyph or a word: itself while it reaches
/// 3:1 on each of [grounds], else moved in tone until it does. A theme may
/// suggest an accent, or set surfaces, on which it is lost. Null when no
/// tone of it can be read on all of them.
Color? shellInkOnAll(Color own, List<Color> grounds) {
  if (grounds.every((ground) => shellDrawnContrast(own, ground) >= 3)) {
    return own;
  }
  final lights = [for (final ground in grounds) ground.computeLuminance()];
  bool read(Color ink) {
    final light = ink.computeLuminance() + 0.05;
    return lights.every(
      (ground) =>
          math.max(light, ground + 0.05) / math.min(light, ground + 0.05) >= 3,
    );
  }

  final hsl = HSLColor.fromColor(own.withValues(alpha: 1));
  for (var step = 0; step <= 100; step++) {
    for (final way in [step, -step]) {
      final lightness = hsl.lightness + way / 100;
      if (lightness < 0 || lightness > 1) continue;
      final moved = hsl.withLightness(lightness).toColor();
      if (read(moved)) return moved;
    }
  }
  return null;
}

/// [accent] as an ink on [colors]' surfaces ([shellInkOnAll]), else the
/// panel's ink.
Color shellAccentInk(Color accent, ShellColorScheme colors) =>
    shellInkOnAll(accent, shellGrounds(colors)) ?? colors.panelText;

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

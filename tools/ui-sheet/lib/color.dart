// Colour arithmetic for the sheet: parse the exported hex values, composite
// a translucent fill over what is under it, and the WCAG contrast ratio.
import 'dart:math' as math;

class Rgba {
  const Rgba(this.r, this.g, this.b, [this.a = 1]);

  /// `#rrggbb` or `#rrggbbaa`.
  factory Rgba.hex(String hex) {
    final h = hex.replaceFirst('#', '');
    int at(int i) => int.parse(h.substring(i, i + 2), radix: 16);
    return Rgba(
      at(0) / 255,
      at(2) / 255,
      at(4) / 255,
      h.length >= 8 ? at(6) / 255 : 1,
    );
  }

  final double r, g, b, a;

  /// This colour drawn over [under], which is opaque.
  Rgba over(Rgba under) => Rgba(
    r * a + under.r * (1 - a),
    g * a + under.g * (1 - a),
    b * a + under.b * (1 - a),
  );

  Rgba withAlpha(double alpha) => Rgba(r, g, b, alpha);

  double get luminance {
    double channel(double c) => c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
  }

  /// (max − min) of R, G, B: the spec's measure of a preset's strength.
  double get chroma => [r, g, b].reduce(math.max) - [r, g, b].reduce(math.min);

  String get css {
    String two(double c) =>
        (c * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return a >= 1
        ? '#${two(r)}${two(g)}${two(b)}'
        : '#${two(r)}${two(g)}${two(b)}${two(a)}';
  }
}

double contrast(Rgba x, Rgba y) {
  final a = x.luminance, b = y.luminance;
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

String ratio(double value) => '${value.toStringAsFixed(1)} : 1';

import 'package:flutter/widgets.dart';

/// The rotate button's sizes and timings that the shell theme has no token
/// for. Everything else comes from the theme: the corner inset (the touch
/// spacing's `xl`), the disc's padding around the glyph (`s`), the panel
/// fill, hairline, shadow colour, ink, veil, the entrance and fade
/// (`motion.quick`) and the press (`motion.pressHold`).
abstract final class RotationSuggestionStyle {
  /// The touch icon button's hit area; the disc sits in its middle.
  static const double hit = 72;

  /// The glyph, on the icon family's grid. The disc is this plus the
  /// spacing's `s` on each side: 50 at Denial's touch unit.
  static const double glyph = 28;

  /// How long the button stays without a tap, as on Android
  /// (RotationButtonController).
  static const Duration shownFor = Duration(seconds: 5);

  /// The glyph turns into place as the button appears.
  static const Duration glyphTurn = Duration(milliseconds: 240);

  /// A floating panel's one shadow, as a touch surface casts it.
  static const double shadowBlur = 34;
  static const Offset shadowOffset = Offset(0, 10);
}

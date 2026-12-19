import 'package:flutter/widgets.dart';

/// The quick-settings shade's tiles and buttons: sizes, insets, radii
/// (before roundness) and text, at the shade's reference size.
@immutable
class ShellShadeTokens {
  const ShellShadeTokens({
    this.tileRadius = 20,
    this.wideTilePadding = const EdgeInsets.fromLTRB(10, 0, 6, 0),
    this.wideGlyphBox = 42,
    this.wideGlyph = 24,
    this.wideSpinner = 20,
    this.glyphGap = 4,
    this.lineGap = 3,
    this.smallGlyph = 30,
    this.smallSpinner = 22,
    this.smallLabelGap = 4,
    this.spinnerStroke = 2,
    this.title = const TextStyle(
      fontSize: 14,
      height: 1.08,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.none,
    ),
    this.subtitle = const TextStyle(
      fontSize: 10.5,
      height: 1,
      decoration: TextDecoration.none,
    ),
    this.smallLabel = const TextStyle(
      fontSize: 10,
      height: 1,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
      decoration: TextDecoration.none,
    ),
    this.detailsRadius = 10,
    this.detailsSize = 24,
    this.detailsGlyph = 17,
    this.roundButtonRadius = 18,
    this.roundButtonSize = 36,
    this.roundButtonGlyph = 20,
    this.actionGap = 12,
    this.focusBorder = 1.5,
  });

  /// Denial's shade.
  static const ShellShadeTokens denial = ShellShadeTokens();

  final double tileRadius;
  final EdgeInsets wideTilePadding;
  final double wideGlyphBox;
  final double wideGlyph;
  final double wideSpinner;

  /// A wide tile's glyph to its words.
  final double glyphGap;

  /// A tile's name to the line under it.
  final double lineGap;
  final double smallGlyph;
  final double smallSpinner;

  /// A square tile to the label under it.
  final double smallLabelGap;
  final double spinnerStroke;
  final TextStyle title;
  final TextStyle subtitle;
  final TextStyle smallLabel;
  final double detailsRadius;
  final double detailsSize;
  final double detailsGlyph;
  final double roundButtonRadius;
  final double roundButtonSize;
  final double roundButtonGlyph;

  /// Between the shade's round buttons.
  final double actionGap;

  /// A focused tile's outline.
  final double focusBorder;
}

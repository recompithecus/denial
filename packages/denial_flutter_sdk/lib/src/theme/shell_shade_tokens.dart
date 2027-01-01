import 'package:flutter/widgets.dart';

/// The quick-settings shade's tiles and buttons: sizes, insets, radii
/// (before roundness) and text, in the shade's reference units.
@immutable
class ShellShadeTokens {
  const ShellShadeTokens({
    this.tileRadius = 20,
    this.wideTilePadding = const EdgeInsets.fromLTRB(8, 0, 6, 0),
    this.wideGlyphBox = 38,
    this.wideGlyph = 24,
    this.wideSpinner = 20,
    this.glyphGap = 2,
    this.lineGap = 3,
    this.meterGap = 5,
    this.meterHeight = 3,
    this.meterTrack = 0.16,
    this.smallGlyph = 30,
    this.smallSpinner = 22,
    this.spinnerStroke = 2,
    this.title = const TextStyle(
      fontSize: 18,
      height: 1.08,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.none,
    ),
    this.subtitle = const TextStyle(
      fontSize: 14,
      height: 1,
      decoration: TextDecoration.none,
    ),
    this.dialogTileFill = 0.12,
    this.detailsRadius = 10,
    this.detailsSize = 24,
    this.detailsExpandSize = 44,
    this.detailsGlyph = 17,
    this.roundButtonRadius = 18,
    this.roundButtonSize = 36,
    this.roundButtonGlyph = 20,
    this.actionGap = 12,
    this.border = 1,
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

  /// A wide tile's meter (Mobile data's share of its limit): its gap
  /// under the line above, its height, and its track as the tile's ink at
  /// this alpha. It is rounded at its ends.
  final double meterGap;
  final double meterHeight;
  final double meterTrack;
  final double smallGlyph;
  final double smallSpinner;
  final double spinnerStroke;

  /// A wide tile's name; coloured by the tile.
  final TextStyle title;

  /// The line under a wide tile's name; coloured by the tile.
  final TextStyle subtitle;

  /// An off tile inside a dialog: ink at this alpha over the dialog.
  final double dialogTileFill;
  final double detailsRadius;
  final double detailsSize;

  /// The details button while it expands its tile in place.
  final double detailsExpandSize;
  final double detailsGlyph;
  final double roundButtonRadius;
  final double roundButtonSize;
  final double roundButtonGlyph;

  /// Between the shade's round buttons.
  final double actionGap;

  /// An outline at rest, and a focused one.
  final double border;
  final double focusBorder;
}

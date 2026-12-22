import 'package:flutter/widgets.dart';

/// A phone's notification cards, wherever they show: a banner, the lock
/// screen and the shade's list. Sizes are at the shade's reference scale
/// (the shade passes them through its visual scale); text sizes are
/// logical font sizes. The card's corners and fill are the theme's panel
/// radius and colours.
///
/// Denial's values are what upstream's widgets draw.
@immutable
class ShellNotificationTokens {
  const ShellNotificationTokens({
    this.horizontalMargin = 16,
    this.rowSpacing = 10,
    this.horizontalContentInset = 20,
    this.verticalContentInset = 20,
    this.leadingArtwork = 56,
    this.contentArtwork = 48,
    this.leadingGap = 14,
    this.contentGap = 12,
    this.groupHeaderFontSize = 15,
    this.groupHeaderWeight = FontWeight.w600,
    this.titleFontSize = 20,
    this.titleWeight = FontWeight.w700,
    this.titleHeight = 1.2,
    this.bodyFontSize = 18,
    this.bodyHeight = 1.34,
    this.copySpacing = 4,
    this.sectionSpacing = 11,
    this.progressHeight = 3,
    this.groupLineSummaryWeight = FontWeight.w600,
    this.actionHeight = 48,
    this.actionMinimumWidth = 48,
    this.actionHorizontalInset = 12,
    this.actionSpacing = 7,
    this.actionRadius = 12,
    this.actionFontSize = 17,
    this.actionWeight = FontWeight.w700,
    this.detailsExtent = 48,
    this.detailsIcon = 22,
    this.dismissExtent = 30,
    this.dismissIcon = 17,
    this.dismissRadius = 11,
    this.outline = true,
  });

  /// Denial's cards.
  static const ShellNotificationTokens denial = ShellNotificationTokens();

  /// A card to the screen's sides, and between two cards.
  final double horizontalMargin;
  final double rowSpacing;

  /// A card's content to its edges.
  final double horizontalContentInset;
  final double verticalContentInset;

  /// The app's icon or picture at a card's start, and a picture in its copy.
  final double leadingArtwork;
  final double contentArtwork;

  /// The leading picture to the words, and the words to a content picture.
  final double leadingGap;
  final double contentGap;

  /// A stacked group's app, count and time over its card.
  final double groupHeaderFontSize;
  final FontWeight groupHeaderWeight;

  /// A card's title and body.
  final double titleFontSize;
  final FontWeight titleWeight;
  final double titleHeight;
  final double bodyFontSize;
  final double bodyHeight;

  /// The title to the body, and the copy to progress or actions.
  final double copySpacing;
  final double sectionSpacing;
  final double progressHeight;

  /// The summary that leads a group member's one line.
  final FontWeight groupLineSummaryWeight;

  /// An action button under the copy: height, least width, side inset,
  /// gap to the next, corners, text size and weight.
  final double actionHeight;
  final double actionMinimumWidth;
  final double actionHorizontalInset;
  final double actionSpacing;
  final double actionRadius;
  final double actionFontSize;
  final FontWeight actionWeight;

  /// The chevron that expands a card: its hit area and glyph.
  final double detailsExtent;
  final double detailsIcon;

  /// The cross that dismisses a card: its hit area, glyph and corners.
  final double dismissExtent;
  final double dismissIcon;
  final double dismissRadius;

  /// A hairline round a phone's card where it is not glass.
  final bool outline;
}

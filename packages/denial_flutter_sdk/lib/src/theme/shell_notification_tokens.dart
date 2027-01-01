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
    this.fill = ShellNotificationFill.panel,
    this.bannerFill = ShellNotificationFill.panel,
    this.bannerOutline,
    this.bannerMaxWidth = double.infinity,
    this.listMaxWidth = double.infinity,
    this.meta = ShellNotificationMeta.groupHeader,
    this.metaFontSize = 14,
    this.metaWeight = FontWeight.w400,
    this.bodyMaxLines = 2,
    this.bodySecondaryInk = false,
    this.actionStyle = ShellNotificationActionStyle.filled,
    this.actionsAlwaysShown = false,
    this.dismissButton = false,
    this.dismissInset = 11,
    this.grouping = ShellNotificationGrouping.stackedCard,
    this.groupIcon = 22,
    this.groupHeadTop = 16.5,
    this.groupHeadExtent = 44,
    this.groupRowInset = 55,
    this.groupRowEndInset = 66,
    this.groupRowSpacing = 16.5,
    this.groupRows = 3,
    this.lockGroupRows = 1,
    this.themeCorners = false,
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

  /// A card's fill in a list (the shade, the lock screen), and a banner's,
  /// which floats over an app; [bannerOutline] is the banner's hairline,
  /// null as [outline].
  final ShellNotificationFill fill;
  final ShellNotificationFill bannerFill;
  final bool? bannerOutline;

  /// The widest a banner, and the shade's list of cards, may be; wider
  /// screens centre them.
  final double bannerMaxWidth;
  final double listMaxWidth;

  /// Where a card names its app and time, and their text.
  final ShellNotificationMeta meta;
  final double metaFontSize;
  final FontWeight metaWeight;

  /// A folded card's body: its most lines, and whether it takes the second
  /// ink instead of the first.
  final int bodyMaxLines;
  final bool bodySecondaryInk;

  /// How an action looks, and whether a card shows its actions before it
  /// is expanded.
  final ShellNotificationActionStyle actionStyle;
  final bool actionsAlwaysShown;

  /// A cross in a card's top corner, [dismissInset] from its top and end
  /// edges, beside the swipe; Denial's phone cards only swipe away.
  final bool dismissButton;
  final double dismissInset;

  /// How the notifications of one group (by default one app) show together.
  final ShellNotificationGrouping grouping;

  /// A per-app group ([ShellNotificationGrouping.appGroup]): its head's
  /// icon, the head's top inset and least height, where a row's words start
  /// and end, the space above and under a row, and the most rows it shows
  /// in the shade and on the lock screen before one line counts the rest.
  final double groupIcon;
  final double groupHeadTop;
  final double groupHeadExtent;
  final double groupRowInset;
  final double groupRowEndInset;
  final double groupRowSpacing;
  final int groupRows;
  final int lockGroupRows;

  /// Cards, groups and banners take the theme's notification radius
  /// ([ShellRadiusScale.notification]) at the user's roundness, the same on
  /// screen in the shade, on the lock and over an app. Denial's cards keep
  /// the panel's shape standalone and the quick tiles' in the shade.
  final bool themeCorners;
}

/// A phone card's fill: the panels' gradient, or the first tier of fill.
enum ShellNotificationFill { panel, tier1 }

/// Where a card names its app and time: in a stacked group's header only
/// (Denial), or on a line after the body (the words lead).
enum ShellNotificationMeta { groupHeader, afterBody }

/// An action as a filled button, or as a word with no fill.
enum ShellNotificationActionStyle { filled, words }

/// One group's notifications: its newest card with the next members' lines
/// under it (Denial), or one group with the app named once in a head, a
/// row per notification and a line for the rest.
enum ShellNotificationGrouping { stackedCard, appGroup }

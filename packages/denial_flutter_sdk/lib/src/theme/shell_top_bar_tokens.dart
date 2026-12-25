import 'package:flutter/foundation.dart';

/// How the desktop's system bar is drawn.
enum ShellTopBarStyle {
  /// Denial's floating pills over the bare wallpaper, with a graph per load
  /// and the accent on every one of them.
  pills,

  /// One opaque strip of words and numbers on the panel's colour. The
  /// workspaces lead, everything else ends the bar, the time last. The
  /// accent is only on what is on: Do Not Disturb, and music while it
  /// plays. What does not fit moves into a "More" menu, one item at a time.
  line,
}

/// The desktop's system bar. Denial's values draw it as upstream does; every
/// size but [dashboardAtTime] applies to [ShellTopBarStyle.line] alone.
///
/// The bar's edge, thickness and outputs stay the user's settings.
@immutable
class ShellTopBarTokens {
  const ShellTopBarTokens({
    this.style = ShellTopBarStyle.pills,
    this.item = 24,
    this.itemInset = 9,
    this.itemGap = 6,
    this.edgeInset = 6,
    this.groupGap = 18,
    this.glyph = 16,
    this.trayIcon = 16,
    this.songWidth = 240,
    this.menuWidth = 240,
    this.menuRow = 36,
    this.menuInset = 6,
    this.menuGap = 6,
    this.dashboardAtTime = false,
  });

  /// Denial's bar, as upstream draws it.
  static const ShellTopBarTokens denial = ShellTopBarTokens();

  /// Denial's sizes in [style].
  static const ShellTopBarTokens line = ShellTopBarTokens(
    style: ShellTopBarStyle.line,
  );

  final ShellTopBarStyle style;

  /// An item's height, and a workspace's and a tray icon's width. A thinner
  /// bar makes its items thinner.
  final double item;

  /// An item's edge to its words.
  final double itemInset;

  /// A glyph to the words beside it.
  final double itemGap;

  /// The bar's ends to the first and the last item.
  final double edgeInset;

  /// One group of items to the next.
  final double groupGap;

  /// The music and Do Not Disturb glyphs.
  final double glyph;

  /// An app's icon in the tray.
  final double trayIcon;

  /// The longest song name; a longer one ends in an ellipsis.
  final double songWidth;

  /// The least width of a menu the bar opens.
  final double menuWidth;

  /// A row's height in such a menu.
  final double menuRow;

  /// A menu's edge to its rows.
  final double menuInset;

  /// The bar to a menu.
  final double menuGap;

  /// True: the dashboard opens beside the time, at the bar's end, and so
  /// does the screen edge that opens it. A place the user chose in settings
  /// wins. False: it opens where the settings have it.
  final bool dashboardAtTime;
}

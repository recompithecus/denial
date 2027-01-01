import 'package:flutter/widgets.dart';

/// Home's look on a phone: the names under icons, the app drawer and its
/// search, an open folder, the hold menu and the home editor. Sizes are
/// logical pixels; radii are before the user's roundness; durations are
/// as tuned, and a widget that follows the user's animation speed scales
/// them where it reads them. Spaces that are a
/// step of the theme's unit come from [ShellSpaceScale], not from here.
///
/// Denial's values are what upstream's widgets draw.
@immutable
class ShellHomeTokens {
  const ShellHomeTokens({
    this.label = const TextStyle(
      height: 1.06,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ),
    this.labelShadowBlur = 8,
    this.drawer = const ShellDrawerTokens(),
    this.folder = const ShellFolderTokens(),
    this.holdMenu = const ShellHoldMenuTokens(),
    this.editor = const ShellHomeEditorTokens(),
  });

  /// Denial's home.
  static const ShellHomeTokens denial = ShellHomeTokens();

  /// An icon's name on home, in a folder and in the drawer; the user's
  /// label size and the light ink apply on top.
  final TextStyle label;

  /// The shadow that keeps a name legible over any wallpaper.
  final double labelShadowBlur;

  final ShellDrawerTokens drawer;
  final ShellFolderTokens folder;
  final ShellHoldMenuTokens holdMenu;
  final ShellHomeEditorTokens editor;
}

/// The app drawer and its search field.
@immutable
class ShellDrawerTokens {
  const ShellDrawerTokens({
    this.fieldHeight = 72,
    this.glyph = 30,
    this.pillArea = 60,
    this.narrowWidth = 400,
    this.fieldText = const TextStyle(fontSize: 21),
    this.placeholderWeight = FontWeight.w400,
    this.emptyText = const TextStyle(fontSize: 20),
    this.recentText = const TextStyle(fontSize: 16, height: 1.3),
    this.icon,
    this.tileMaxWidth,
    this.minColumns = 4,
    this.columnGap = 22,
    this.label,
  });

  /// The drawer's icon size; null draws home's tiles (icon and name as home
  /// shows them, columns as home's grid has them), as Denial does.
  final double? icon;

  /// With [icon]: columns are as many as fit tiles at most this wide.
  final double? tileMaxWidth;

  /// With [icon]: never fewer columns than this.
  final int minColumns;

  /// With [icon]: the space between two columns.
  final double columnGap;

  /// With [icon]: an app's name under it; its colour is the drawer's.
  final TextStyle? label;

  /// The search field's height; its clear button is as wide.
  final double fieldHeight;

  /// A glyph inside the field.
  final double glyph;

  /// Under the field while the keyboard is down: room for the home gesture
  /// pill.
  final double pillArea;

  /// Below this width the drawer's edge drops to half a unit.
  final double narrowWidth;

  /// What is typed in the field, over the shell's base text.
  final TextStyle fieldText;

  /// The placeholder's weight; it takes [fieldText] otherwise.
  final FontWeight placeholderWeight;

  /// The line said when a search finds nothing, over the shell's base text.
  final TextStyle emptyText;

  /// The word over the Recent row, over the shell's base text.
  final TextStyle recentText;
}

/// What an open folder's panel is made of.
enum ShellFolderFill {
  /// The frosted wallpaper under [ShellFolderTokens.tint], as Denial draws
  /// it.
  frost,

  /// The theme's floating panel: its panel colours top to bottom, at the
  /// panel opacity (opaque when the theme's tiers are and transparency is
  /// off). Names inside take the panel's ink.
  panel,
}

/// An open folder: a panel grown out of the folder's icon, its name above.
@immutable
class ShellFolderTokens {
  const ShellFolderTokens({
    this.margin = 24,
    this.padding = 22,
    this.gap = 14,
    this.maxTileWidth = 118,
    this.tileHeight = 134,
    this.titleHeight = 72,
    this.radius = 34,
    this.scrim = const Color(0x47000000),
    this.tint = const Color(0x24ffffff),
    this.open = const Duration(milliseconds: 380),
    this.close = const Duration(milliseconds: 300),
    this.title = const TextStyle(
      fontSize: 28,
      height: 1.15,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ),
    this.fill = ShellFolderFill.frost,
    this.edge = false,
    this.label,
  });

  /// The panel to the screen's sides.
  final double margin;

  /// The panel's apps to its edge.
  final double padding;

  /// Between the panel's apps.
  final double gap;
  final double maxTileWidth;
  final double tileHeight;

  /// The band above the panel that holds its name.
  final double titleHeight;
  final double radius;

  /// Over home beneath the frost.
  final Color scrim;

  /// Over the frost inside the panel, with [ShellFolderFill.frost].
  final Color tint;
  final Duration open;
  final Duration close;

  /// The folder's name; light ink and the label's shadow apply on top.
  final TextStyle title;

  /// The panel's material.
  final ShellFolderFill fill;

  /// A hairline (the theme's) round the panel, following its corners as it
  /// grows.
  final bool edge;

  /// The names under the apps inside the panel, at this size whatever the
  /// user's label size; with [ShellFolderFill.panel] in the panel's ink and
  /// without a shadow, else in light ink over the label's shadow. Null draws
  /// home's names, as Denial does.
  final TextStyle? label;
}

/// The menu a hold on an icon opens, on home and in the drawer.
@immutable
class ShellHoldMenuTokens {
  const ShellHoldMenuTokens({
    this.width = 264,
    this.row = 52,
    this.divider = 13,
    this.padding = 6,
    this.iconGap = 12,
    this.margin = 12,
    this.radius = 26,
    this.dim = const Color(0x47000000),
    this.open = const Duration(milliseconds: 320),
    this.handOff = const Duration(milliseconds: 120),
    this.fold = const Duration(milliseconds: 200),
    this.shadow = denialShadow,
    this.rowInset = 14,
    this.rowIcon = 26,
    this.glyph = 22,
    this.rowRadius = 18,
    this.press = 0.08,
    this.pressDuration = const Duration(milliseconds: 90),
    this.rowText = const TextStyle(
      fontSize: 16,
      height: 1.2,
      fontWeight: FontWeight.w500,
    ),
  });

  /// Denial's shadow; a menu with it takes the theme's elevation instead,
  /// when the theme has one.
  static const BoxShadow denialShadow = BoxShadow(
    color: Color(0x38000000),
    blurRadius: 28,
    offset: Offset(0, 10),
  );

  /// The menu's widest; a narrow screen takes less.
  final double width;
  final double row;

  /// The band that holds the line between the app's shortcuts and the
  /// shell's rows.
  final double divider;

  /// Rows to the menu's edge, all sides.
  final double padding;

  /// The menu to the held icon.
  final double iconGap;

  /// The menu to the screen's edges.
  final double margin;
  final double radius;

  /// Over home beneath the menu.
  final Color dim;
  final Duration open;

  /// The menu giving way to a drag.
  final Duration handOff;
  final Duration fold;
  final BoxShadow shadow;

  /// A row's content to its sides, and its icon to its words.
  final double rowInset;

  /// A row's icon box, and the glyph drawn in it.
  final double rowIcon;
  final double glyph;
  final double rowRadius;

  /// Ink over a pressed row, as an alpha.
  final double press;
  final Duration pressDuration;

  /// A row's words; the panel's ink applies on top.
  final TextStyle rowText;
}

/// The home editor: page cards over a dim. Its settings are quick tiles and
/// take the shade's tokens, so [top], [bottom] and the sizes of the island and
/// its rows, which themes may still set, draw nothing.
@immutable
class ShellHomeEditorTokens {
  const ShellHomeEditorTokens({
    this.dim = 0.38,
    this.top = 56,
    this.bottom = 28,
    this.cardsInset = 32,
    this.cardGap = 20,
    this.cardRadius = 28,
    this.cardPadding = 12,
    this.cardFill = 0.12,
    this.cardBorder = 0.32,
    this.cardBorderWidth = 0,
    this.currentBorderWidth = 3,
    this.addGlyph = 40,
    this.addGap = 8,
    this.removeSize = 44,
    this.removeGlyph = 26,
    this.islandGap = 24,
    this.islandMaxWidth = 560,
    this.islandMargin = 16,
    this.islandRadius = 32,
    this.islandPadding = const EdgeInsets.fromLTRB(22, 10, 22, 18),
    this.rowPadding = 10,
    this.rowPlate = 40,
    this.rowGlyph = 21,
    this.rowGap = 14,
    this.lineGap = 2,
    this.chevron = 22,
    this.detail = const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
    this.switchSize = const Size(52, 32),
    this.switchPadding = 4,
    this.knob = 22,
    this.doneGap = 10,
    this.doneHeight = 48,
  });

  /// Black over home behind the editor, as an alpha.
  final double dim;

  /// Under the status inset, and above the screen's bottom.
  final double top;
  final double bottom;

  /// The row of page cards to the screen's sides, and between two cards.
  final double cardsInset;
  final double cardGap;
  final double cardRadius;

  /// A page's thumbnail to its card's edge.
  final double cardPadding;

  /// Light ink over a card, and its outline, as alphas.
  final double cardFill;
  final double cardBorder;
  final double cardBorderWidth;

  /// The open page's outline, in the accent.
  final double currentBorderWidth;

  /// The add-page card's glyph and its gap to the words.
  final double addGlyph;
  final double addGap;

  /// The disc that removes a page, over its card's top edge.
  final double removeSize;
  final double removeGlyph;

  /// The cards to the settings island.
  final double islandGap;
  final double islandMaxWidth;

  /// The island to the screen's sides.
  final double islandMargin;
  final double islandRadius;
  final EdgeInsets islandPadding;

  /// Above and below a row's content.
  final double rowPadding;

  /// A row's glyph disc and its glyph.
  final double rowPlate;
  final double rowGlyph;

  /// A row's disc to its words, and its words to its control.
  final double rowGap;

  /// A row's name to its detail line.
  final double lineGap;
  final double chevron;

  /// A row's detail line; secondary ink applies on top.
  final TextStyle detail;
  final Size switchSize;
  final double switchPadding;
  final double knob;

  /// The last row to Done, and Done's height.
  final double doneGap;
  final double doneHeight;
}

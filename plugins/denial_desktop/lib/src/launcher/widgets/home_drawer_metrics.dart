import 'dart:math' as math;

import 'package:denial_flutter_sdk/applications.dart' show HomeGridLayout;
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';

import '../home_grid_geometry.dart';

/// Every space and size of the app drawer and its search, as the theme
/// sets them. The spaces are steps of the theme's touch unit (`u`; `sp-s`
/// u/2, `sp-sm` 3u/4, `sp-m` u, `sp-l` 3u/2); the sizes and text are the
/// theme's [ShellDrawerTokens].
@immutable
class HomeDrawerMetrics {
  const HomeDrawerMetrics._(this._space, this._drawer);

  factory HomeDrawerMetrics.of(BuildContext context) {
    final theme = ShellTheme.of(context);
    return HomeDrawerMetrics._(
      theme.space(ShellDensity.touch),
      theme.tokens.home.drawer,
    );
  }

  /// The drawer is a dark sheet in every appearance, as home is: it takes
  /// the theme's dark colours.
  static ShellColorScheme colorsOf(BuildContext context) =>
      context.shellTokens.colors.dark;

  final ShellSpace _space;
  final ShellDrawerTokens _drawer;

  /// `edge` (sp-m): the field and the grid to the drawer's sides.
  double get edge => _space.m;

  /// `edge` on a narrow drawer (sp-s): the edge yields before any name
  /// truncates.
  double get narrowEdge => _space.s;

  /// Below this width the edge is [narrowEdge].
  double get narrowWidth => _drawer.narrowWidth;

  /// `page-top` (sp-s): above the first row, under the status bar.
  double get top => _space.s;

  /// (sp-s): between the list and the field under it, which sits at the
  /// bottom, by the thumb.
  double get aboveField => _space.s;

  /// Under the field while the keyboard is down: room for the home gesture
  /// pill.
  double get pillArea => _drawer.pillArea;

  /// (sp-s): the field to the keyboard's top while the keyboard is up.
  double get aboveKeyboard => _space.s;

  /// Between rows of icons (sp-m): as far apart as the columns are.
  double get rowGap => _space.m;

  /// Above and below the line between the apps and what plugins found
  /// (sp-m each).
  double get sectionGap => _space.m;

  /// Around the "nothing found" line, above the field (sp-l).
  double get emptyTop => _space.l;

  /// `label-below` (sp-s): the Recent label to its row.
  double get labelBelow => _space.labelBelow;

  /// `hl` (u/4): how far the best match's pill stands out from its tile.
  double get foundOutset => _space.xs;

  /// How many recently opened apps the Recent row shows, at most: Simon's
  /// choice, 20 Dec 2026. The SDK keeps 8 ([applicationRecentEntryLimit]).
  static const int recentCount = 5;

  /// How much of the accent the best match's pill takes over the sheet.
  /// Proposal: the mock-up's value (app-drawer-design-mock, DIRECTION.md);
  /// Simon chose "accent the best match only" and has not designed the mix.
  static const double foundAccentShare = 0.34;

  // The field --------------------------------------------------------------

  /// The search field's height on touch.
  double get fieldHeight => _drawer.fieldHeight;

  /// `inset` (sp-m): the field's glyph to its rounded end.
  double get fieldInset => _space.inset;

  /// `gap-glyph` (sp-sm): the glyph to the words beside it.
  double get glyphGap => _space.gapGlyph;

  /// A glyph inside the field.
  double get glyph => _drawer.glyph;

  /// The clear button's hit area: the field's full height, square.
  double get clearTarget => _drawer.fieldHeight;

  /// What is typed, and its placeholder in [placeholderWeight].
  TextStyle get fieldText => _drawer.fieldText;
  FontWeight get placeholderWeight => _drawer.placeholderWeight;

  /// The "nothing found" line.
  TextStyle get emptyText => _drawer.emptyText;

  /// The word over the Recent row.
  TextStyle get recentText => _drawer.recentText;

  // The grid ---------------------------------------------------------------

  /// The theme draws the drawer's own tiles ([ShellDrawerTokens.icon]);
  /// otherwise the drawer shows home's tiles in home's columns.
  bool get ownTiles => _drawer.icon != null;

  /// An app's icon in the drawer.
  double get icon => _drawer.icon ?? HomeTileMetrics.icon;

  /// The space between two columns.
  double get columnGap => ownTiles ? _drawer.columnGap : HomeGridLayout.gridGap;

  /// (sp-s): an own tile's icon to its name.
  double get labelGap => _space.s;

  /// An own tile's name; null with home's tiles.
  TextStyle? get label => _drawer.label;

  /// The narrowest an own tile gets, however many columns a theme asks for.
  static const double _leastTile = 24;

  /// The columns for a grid [width] wide: home's [homeColumns], or as many
  /// own tiles as fit.
  int columnsFor(double width, int homeColumns) {
    final max = _drawer.tileMaxWidth;
    if (!ownTiles || max == null) return homeColumns;
    int columns(double tile) =>
        ((width + columnGap) / (tile + columnGap)).floor();
    return math
        .max(_drawer.minColumns, columns(math.max(max, _leastTile)))
        .clamp(1, math.max(1, columns(_leastTile)));
  }

  /// A tile's height, with or without the name under its icon.
  double tileHeight({required bool labels}) {
    if (!ownTiles) {
      return labels ? HomeGridLayout.minTileHeight : HomeTileMetrics.iconBox;
    }
    final style = _drawer.label;
    final line = (style?.fontSize ?? 0) * (style?.height ?? 1);
    return labels ? icon + labelGap + 2 * line : icon;
  }

  /// How wide an own tile draws its icon in its [icon] box while home draws
  /// one [homeIconSize] wide: the user's icon size scales the theme's too.
  double ownIconSize(double homeIconSize) =>
      icon * homeIconSize / HomeTileMetrics.icon;

  /// Where a tile at [tile] draws its icon, in the same coordinates, while
  /// home draws one [homeIconSize] wide.
  Rect iconRectIn(Rect tile, double homeIconSize) => ownTiles
      ? Rect.fromCenter(
          center: Offset(tile.center.dx, tile.top + icon / 2),
          width: ownIconSize(homeIconSize),
          height: ownIconSize(homeIconSize),
        )
      : HomeTileMetrics.iconRectIn(tile, homeIconSize);

  /// The side space for a drawer [width] wide.
  double edgeFor(double width) => width < narrowWidth ? narrowEdge : edge;
}

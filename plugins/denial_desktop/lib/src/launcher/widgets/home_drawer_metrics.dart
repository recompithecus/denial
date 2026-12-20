import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';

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

  /// The "nothing found" line above the field (sp-l).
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

  /// The side space for a drawer [width] wide.
  double edgeFor(double width) => width < narrowWidth ? narrowEdge : edge;
}

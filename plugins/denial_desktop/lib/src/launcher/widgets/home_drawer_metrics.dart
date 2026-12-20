/// Every space and size of the app drawer and its search, in one place.
///
/// The spaces are steps of one touch unit, as Denial's design language
/// sets them (`u` = 22 lp; `sp-s` u/2, `sp-sm` 3u/4, `sp-m` u, `sp-l` 3u/2,
/// `sp-xl` 2u). When that scale changes, change it here.
abstract final class HomeDrawerMetrics {
  /// `u`: the touch unit every space below is a step of.
  static const double unit = 22;

  /// `edge` (sp-m): the field and the grid to the drawer's sides.
  static const double edge = unit;

  /// `edge` on a narrow drawer (sp-s): the edge yields before any name
  /// truncates.
  static const double narrowEdge = unit / 2;

  /// Below this width the edge is [narrowEdge].
  static const double narrowWidth = 400;

  /// Above the field, under the status bar (sp-m, the page top without a
  /// bar).
  static const double top = unit;

  /// `gap-group` (sp-m): the field to the grid under it.
  static const double belowField = unit;

  /// Under the last row while the keyboard is down: room for the home
  /// gesture pill (the drawer's clearance before search).
  static const double pillArea = 72;

  /// Under the last row while the keyboard is up (sp-m above its top).
  static const double aboveKeyboard = unit;

  /// Between rows of icons (sp-m): as far apart as the columns are.
  static const double rowGap = unit;

  /// Above and below the line between the apps and what plugins found
  /// (sp-m each).
  static const double sectionGap = unit;

  /// The "nothing found" line under the field (sp-l).
  static const double emptyTop = unit * 3 / 2;

  // The field --------------------------------------------------------------

  /// The search field's height on touch.
  static const double fieldHeight = 60;

  /// `inset` (sp-m): the field's glyph to its rounded end.
  static const double fieldInset = unit;

  /// `gap-glyph` (sp-sm): the glyph to the words beside it.
  static const double glyphGap = unit * 3 / 4;

  /// A glyph inside the field: the key-size glyph of the icon family.
  static const double glyph = 24;

  /// The clear button's hit area: the field's full height, square.
  static const double clearTarget = fieldHeight;

  /// `title`: what is typed and its placeholder.
  static const double textSize = 20;

  /// `body`: the "nothing found" line.
  static const double bodySize = 16;

  /// The side space for a drawer [width] wide.
  static double edgeFor(double width) =>
      width < narrowWidth ? narrowEdge : edge;
}

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/shell_theme.dart';

/// The app menu's sizes, colours and timings that the shell theme has no
/// token for yet. Kept in one place so a later theme pass can move them
/// into the theme. Everything else comes from [ShellThemeData] and
/// [ShellColorScheme]: the panel fill, hairline, text colours, the accent
/// and the menu's radius (the chip radius, scaled by the roundness).
abstract final class AppMenuStyle {
  // Hold and hand-off ---------------------------------------------------------

  /// A held icon stays put, banded, until the finger passes this distance;
  /// then the menu closes and the icon drags.
  static const double dragSlop = 24;

  /// Home dims by this much behind a held icon and its menu.
  static const double dimAlpha = 0.28;
  static const Duration dim = Duration(milliseconds: 160);

  /// The menu leaves this fast when a drag takes over, shrinking to this.
  static const Duration handOff = Duration(milliseconds: 120);
  static const double handOffScale = 0.96;

  /// The rows appear once the menu has grown this far.
  static const double contentFrom = 0.45;

  /// A press that moves this far on the lifted icon drags it.
  static const double touchSlop = 18;

  /// A lifted icon catching up with the finger, or springing back by its
  /// cell: stiff and a little under critical damping (0.82).
  static const SpringDescription catchUp = SpringDescription(
    mass: 1,
    stiffness: 620,
    damping: 40.8,
  );

  // Rows ------------------------------------------------------------------------

  /// The armed Uninstall row, and only that.
  static const Color destructive = Color(0xffd2453b);
  static const Duration arm = Duration(milliseconds: 160);

  static const List<BoxShadow> phoneShadow = [
    BoxShadow(color: Color(0x6b000000), blurRadius: 34, offset: Offset(0, 10)),
  ];
  static const List<BoxShadow> deskShadow = [
    BoxShadow(color: Color(0x73000000), blurRadius: 26, offset: Offset(0, 8)),
  ];

  // Undo bar ----------------------------------------------------------------

  static const double undoBarHeight = 76;
  static const double undoBarMaxWidth = 560;
  static const double undoBarMargin = 22;
  static const Size undoButton = Size(110, 60);
  static const Duration undoShown = Duration(seconds: 4);
  static const Duration undoIn = Duration(milliseconds: 220);
  static const Duration undoOut = Duration(milliseconds: 160);
  static const List<BoxShadow> undoShadow = [
    BoxShadow(color: Color(0x73000000), blurRadius: 28, offset: Offset(0, 8)),
  ];
}

/// The sizes of one menu: a phone's, for a finger, or a desk's, for a
/// pointer.
@immutable
class AppMenuMetrics {
  const AppMenuMetrics._({
    required this.row,
    required this.separator,
    required this.label,
    required this.glyph,
    required this.icon,
    required this.paddingX,
    required this.gapX,
    required this.unit,
    required this.minWidth,
    required this.baseRadius,
    required this.shadow,
  });

  static const phone = AppMenuMetrics._(
    row: 72,
    separator: 13,
    label: 20,
    glyph: 28,
    icon: 34,
    paddingX: 22,
    gapX: 18,
    unit: 22,
    minWidth: 300,
    baseRadius: 21,
    shadow: AppMenuStyle.phoneShadow,
  );

  static const desk = AppMenuMetrics._(
    row: 38,
    separator: 9,
    label: 14,
    glyph: 18,
    icon: 20,
    paddingX: 12,
    gapX: 12,
    unit: 12,
    minWidth: 200,
    baseRadius: 10.5,
    shadow: AppMenuStyle.deskShadow,
  );

  final double row;

  /// A finger's menu or a pointer's: the theme sizes its spacing for it.
  ShellDensity get density =>
      identical(this, desk) ? ShellDensity.pointer : ShellDensity.touch;
  final double separator;
  final double label;
  final double glyph;
  final double icon;
  final double paddingX;
  final double gapX;

  /// The spacing unit the menu's highlights derive from: the home grid's
  /// gutter for a finger, about half of it for a pointer.
  final double unit;

  /// How far a pressed or focused row's fill stands in from the row on
  /// every side: the theme's, else a quarter of [unit]. Rows touch, so two
  /// highlighted neighbours always leave twice this between them (11 for a
  /// finger, 6 for a pointer).
  double highlightInset(ShellThemeData theme) =>
      theme.tokens.states.highlightInset?.of(density) ?? unit / 4;

  /// The corners of a row's fill in a menu whose corners are [menuRadius]:
  /// it follows the menu's curve, and never drops below 0.55 of it.
  double highlightRadius(ShellThemeData theme, double menuRadius) =>
      math.max(menuRadius - highlightInset(theme), menuRadius * 0.55);
  final double minWidth;

  /// Before the interface roundness; a phone's is the chip radius.
  final double baseRadius;
  final List<BoxShadow> shadow;

  /// The most of an app's own shortcuts a menu shows.
  static const int maxShortcuts = 4;
}

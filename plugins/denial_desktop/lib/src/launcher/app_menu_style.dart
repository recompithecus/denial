import 'package:flutter/widgets.dart';

/// The app menu's sizes, colours and timings that the shell theme has no
/// token for yet. Kept in one place so a later theme pass can move them
/// into the theme. Everything else comes from [ShellThemeData] and
/// [ShellColorScheme]: the panel fill, hairline, text colours, the accent
/// and the menu's radius (the chip radius, scaled by the roundness).
abstract final class AppMenuStyle {
  /// A pressed Undo.
  static const Color pressedFill = Color(0x29ffffff);

  /// The armed Uninstall row, and only that.
  static const Color destructive = Color(0xffd2453b);

  // Undo bar ----------------------------------------------------------------

  static const double undoBarHeight = 76;
  static const double undoBarMaxWidth = 560;
  static const double undoBarMargin = 22;
  static const double undoLabel = 19;
  static const Size undoButton = Size(110, 60);
  static const Duration undoShown = Duration(seconds: 4);
  static const Duration undoIn = Duration(milliseconds: 220);
  static const Duration undoOut = Duration(milliseconds: 160);
  static const List<BoxShadow> undoShadow = [
    BoxShadow(color: Color(0x73000000), blurRadius: 28, offset: Offset(0, 8)),
  ];
}

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

/// Denial's drawings where they do not mean what they mean elsewhere, named
/// by what they mean here. Each is the same glyph as its twin in [Icons];
/// the fallback family, which no font has and no glyph needs, tells them
/// apart to a theme's icons.
abstract final class ShellIcons {
  /// The next page, where [Icons.chevron_right_rounded] opens one.
  static const IconData nextPage = IconData(
    0xf63b,
    fontFamily: 'MaterialIcons',
    matchTextDirection: true,
    fontFamilyFallback: ['${meaningPrefix}next-page'],
  );

  /// Quiet fans, where [Icons.bedtime_rounded] is sleep.
  static const IconData powerQuiet = IconData(
    0xf5b8,
    fontFamily: 'MaterialIcons',
    fontFamilyFallback: ['${meaningPrefix}power-quiet'],
  );

  /// Back to how it was, where [Icons.restart_alt_rounded] restarts.
  static const IconData reset = IconData(
    0xf0106,
    fontFamily: 'MaterialIcons',
    fontFamilyFallback: ['${meaningPrefix}reset'],
  );

  /// Denial starts again, where [Icons.refresh_rounded] is another try.
  static const IconData restartShell = IconData(
    0xf00e9,
    fontFamily: 'MaterialIcons',
    fontFamilyFallback: ['${meaningPrefix}restart-shell'],
  );

  static const String meaningPrefix = 'denial-meaning:';
}

import 'package:flutter/widgets.dart';

import 'shell_density.dart';

/// The line round a floating surface, in the scheme's hairline colour.
@immutable
class ShellHairline {
  const ShellHairline({required this.width, required this.alpha});

  /// Zero draws none.
  final double width;
  final double alpha;
}

/// The one shadow under a floating surface: black at [alpha].
@immutable
class ShellElevationShadow {
  const ShellElevationShadow({
    required this.offset,
    required this.blur,
    required this.alpha,
  });

  final Offset offset;
  final double blur;
  final double alpha;
}

/// What sets a surface that floats over content (a menu, a dialog, a panel,
/// a banner) off from it, and whether what lies in flow is set off too.
/// Outlines in flow are [ShellStateStyle.inFlowOutlines].
@immutable
class ShellElevationTokens {
  const ShellElevationTokens({
    this.hairline,
    this.shadow,
    this.inFlowShadows = false,
  });

  /// Denial's: a hairline in the scheme's own colour and strength round
  /// every floating surface, and a shadow of its own under a few of them.
  static const ShellElevationTokens denial = ShellElevationTokens();

  /// Null draws the scheme's hairline, one wide.
  final ShellByInput<ShellHairline>? hairline;

  /// Null leaves each surface the shadow Denial gave it, or none.
  final ShellByInput<ShellElevationShadow>? shadow;

  /// Whether cards in a list or panel cast [shadow] as well.
  final bool inFlowShadows;
}

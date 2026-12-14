import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../shell_theme.dart';
import 'ink_fitted_icon.dart';

/// Connection and signal-strength glyph shared by mobile and desktop surfaces.
class WifiStatusIcon extends StatelessWidget {
  const WifiStatusIcon({
    super.key,
    required this.active,
    this.strength = 0,
    this.size = 17,
    this.inkHeight,
    this.color,
  });

  final bool active;
  final int strength;

  /// The icon's em square. Ignored when [inkHeight] is set.
  final double size;

  /// When set, every strength draws its fan this tall, in a box the size of
  /// the fan, so it lines up with marks drawn to the same height.
  final double? inkHeight;
  final Color? color;

  // The glyphs' bounds in the Material Icons font (units of 512, baseline at
  // the square's bottom). The full fan is a smaller drawing than the 1-3 bar
  // fans, so one em size gives five different heights.
  static const _fullFan = GlyphInk(0.0681, 0.1855, 0.9319, 0.8164);
  static const _barFan = GlyphInk(0.0183, 0.1660, 0.9817, 0.8574);
  static const _oneBarFan = GlyphInk(0, 0.1660, 1, 0.8750);
  static const _off = GlyphInk(0.0681, 0.0859, 0.9319, 0.8164);

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? context.shellColors.textPrimary;
    // Quarters of the strength, like the cellular bars.
    final bars = (strength.clamp(0, 100) / 25).ceil();
    final (icon, ink) = !active
        ? (Icons.wifi_off_rounded, _off)
        : switch (bars) {
            0 => (Icons.signal_wifi_0_bar_rounded, _barFan),
            1 => (Icons.network_wifi_1_bar_rounded, _oneBarFan),
            2 => (Icons.network_wifi_2_bar_rounded, _barFan),
            3 => (Icons.network_wifi_3_bar_rounded, _barFan),
            _ => (Icons.wifi_rounded, _fullFan),
          };
    final tint = active ? foreground : foreground.withValues(alpha: 0.35);
    final inkHeight = this.inkHeight;
    if (inkHeight != null) {
      return InkFittedIcon(
        icon: icon,
        ink: ink,
        height: inkHeight,
        color: tint,
      );
    }
    return Icon(icon, color: tint, size: size);
  }
}

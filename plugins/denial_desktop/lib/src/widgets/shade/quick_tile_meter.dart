import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/shell_color_scheme.dart';

/// What a wide tile's bar shows: the share used, 0 to 1, and whether it
/// is at a limit, which only then turns it red.
@immutable
class QuickTileMeter {
  const QuickTileMeter({required this.fraction, this.atLimit = false});

  final double fraction;
  final bool atLimit;

  @override
  bool operator ==(Object other) =>
      other is QuickTileMeter &&
      other.fraction == fraction &&
      other.atLimit == atLimit;

  @override
  int get hashCode => Object.hash(fraction, atLimit);

  @override
  String toString() => 'QuickTileMeter($fraction, atLimit: $atLimit)';
}

/// A thin rounded bar in the tile's own ink: a faint track and the used
/// share over it. The tile's line says the same in words.
class QuickTileMeterBar extends StatelessWidget {
  const QuickTileMeterBar({required this.meter, required this.ink, super.key});

  static const double _height = 3;
  static const double _trackAlpha = 0.16;

  final QuickTileMeter meter;
  final Color ink;

  /// The shell's bad color for the surface [ink] is drawn on. A lit tile's
  /// accent can be light in the dark appearance, so its ink decides which
  /// scheme's red reads on it, not the appearance.
  static Color limitColor(Color ink) => ink.computeLuminance() < 0.18
      ? ShellColorScheme.light.performanceBad
      : ShellColorScheme.dark.performanceBad;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(_height / 2);
    final fill = meter.atLimit ? limitColor(ink) : ink;
    return ExcludeSemantics(
      child: SizedBox(
        height: _height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ink.withValues(alpha: _trackAlpha),
            borderRadius: radius,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: meter.fraction.clamp(0.0, 1.0).toDouble(),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: fill, borderRadius: radius),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

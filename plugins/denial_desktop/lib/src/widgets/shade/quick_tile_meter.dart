part of 'quick_settings_tiles.dart';

/// What a wide tile's bar shows: the share used, 0 to 1, and whether it
/// is at a limit, which only then turns it the theme's bad color.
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
}

/// A thin rounded bar in the tile's own ink: a faint track and the used
/// share over it.
class _TileMeter extends StatelessWidget {
  const _TileMeter({required this.meter, required this.ink});

  final QuickTileMeter meter;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final shade = context.shellTokens.shade;
    final radius = BorderRadius.circular(shade.meterHeight / 2);
    final fill = meter.atLimit ? context.shellColors.performanceBad : ink;
    return ExcludeSemantics(
      child: SizedBox(
        height: shade.meterHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ink.withValues(alpha: shade.meterTrack),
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

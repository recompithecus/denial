/// The fill levels of a stepped bar, as shares of its height. The first stop
/// fills [first] of the bar; the others share the rest equally.
///
/// Everything that needs a step's place reads it here: the fill, the ticks,
/// the snapping and the finger.
final class LiquidBarSteps {
  /// Equal steps: the first is as high as the others.
  const LiquidBarSteps(this.count) : first = 1 / count, assert(count > 0);

  const LiquidBarSteps._(this.count, this.first);

  /// Steps for a bar [height] tall whose icon is centred [iconInset] from its
  /// bottom. The first step is twice that inset, so the icon is in the middle
  /// between the bottom and the first tick. A bar too low for that gets equal
  /// steps.
  factory LiquidBarSteps.aroundIcon(
    int count, {
    required double height,
    required double iconInset,
  }) {
    final first = 2 * iconInset / height;
    return count > 1 && first > 0 && first <= _mostFirst
        ? LiquidBarSteps._(count, first)
        : LiquidBarSteps(count);
  }

  /// The largest share the first step may take: above half of the bar, the
  /// other steps would be too low to tell apart.
  static const double _mostFirst = 0.5;

  final int count;
  final double first;

  /// From one stop to the next above it.
  double get increment => count > 1 ? (1 - first) / (count - 1) : 1;

  double fill(int step) => step >= count - 1
      ? 1
      : step <= 0
      ? first
      : first + step * increment;

  /// The stop nearest to [level].
  int index(double level) =>
      ((level - first) / increment).round().clamp(0, count - 1);

  double snap(double level) => fill(index(level));

  String read(double level) => '${index(level) + 1}';

  @override
  bool operator ==(Object other) =>
      other is LiquidBarSteps && other.count == count && other.first == first;

  @override
  int get hashCode => Object.hash(count, first);
}

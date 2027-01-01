/// Equal fill levels. The first stop is one step above empty.
final class LiquidBarSteps {
  const LiquidBarSteps(this.count) : assert(count > 0);

  final int count;

  double get increment => 1 / count;

  double fill(int step) => (step + 1).clamp(1, count) / count;

  int index(double level) => (level * count).round().clamp(1, count) - 1;

  double snap(double level) => fill(index(level));

  String read(double level) => '${index(level) + 1}';
}

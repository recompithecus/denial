import 'dart:math' as math;

/// The phone remembers IDs rather than snapshots. The second card is the
/// deck anchor even after swapping positions, so the row never jumps.
class PhoneSplit {
  const PhoneSplit(
    this.anchor,
    this.partner, {
    this.swapped = false,
    this.share = 5000,
  });

  final int anchor;
  final int partner;
  final bool swapped;
  final int share;

  int get first => swapped ? anchor : partner;
  int get second => swapped ? partner : anchor;
  bool contains(int? id) => id == first || id == second;
  int other(int id) => first == id ? second : first;
  PhoneSplit swap() =>
      PhoneSplit(anchor, partner, swapped: !swapped, share: share);
  PhoneSplit resize(int value) =>
      PhoneSplit(anchor, partner, swapped: swapped, share: value);

  PhoneSplit? available(bool Function(int) open) =>
      open(first) && open(second) ? this : null;
}

/// AOSP DividerSnapAlgorithm, in panel logical pixels. Use the fixed-ratio
/// targets across a wide panel: 16:9 there is below the 220 dp minimum.
class SplitAxis {
  SplitAxis(double width, double height)
    : across = width > height,
      length = math.max(width, height).roundToDouble(),
      short = math.min(width, height);
  final bool across;
  final double length;
  final double short;
  static const divider = 10.0;
  static const status = 48.0;
  double get room => math.max(0, length - divider);
  double get middle => (room / 2).roundToDouble();
  double get first {
    final inset = across ? 0.0 : status;
    final size = across
        ? (length * .3415).floorToDouble() - divider / 2
        : (short * 9 / 16).floorToDouble();
    final edge = size + inset;
    return size >= 220 && edge < middle ? edge : middle;
  }

  double get last => first == middle ? middle : room - first;
  List<double> get targets => [first, middle, last];
  double nearest(List<double> choices, double at) =>
      choices.reduce((a, b) => (a - at).abs() <= (b - at).abs() ? a : b);
  double position(int share) => nearest(targets, room * share / 10000);
  int share(double at) => at == middle || room == 0
      ? 5000
      : (10000 * at / room).round().clamp(1, 9999);
  double release(double at, double speed) {
    if (at < first && speed < -600) return -divider;
    if (at > last && speed > 600) return length;
    if (speed.abs() < 400) return nearest([-divider, ...targets, length], at);
    return speed < 0 ? first : last;
  }

  double lift(double at, double keyboard, bool lowerFocused) =>
      !across && lowerFocused
      ? math.min(keyboard.roundToDouble(), (at * .7).floorToDouble())
      : 0;
}

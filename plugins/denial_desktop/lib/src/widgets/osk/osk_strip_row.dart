import 'dart:math' as math;

/// The keys of the strip's terminal row, in the order they stand.
enum OskStripKey {
  escape,
  tab,
  ctrl,
  alt,
  left,
  up,
  down,
  right,
  pipe,
  tilde,
  slash,
  minus,
  home,
  end,
  pageUp,
  pageDown,
  delete,
}

/// The terminal row in the suggestion strip's middle: one sideways row of
/// keys a letter key's pitch apart, or closer so the first eight fit, but
/// never closer than [minPitch]. The keyboard keeps its height.
///
/// A pure function of the room the strip's middle has, the board's letter
/// pitch and its key gap.
class OskStripRowPlan {
  const OskStripRowPlan._({
    required this.pitch,
    required this.gap,
    required this.keys,
  });

  factory OskStripRowPlan.of({
    required double width,
    required double letterPitch,
    required double gap,
  }) {
    final room = math.max(0.0, width);
    final pitch = math.max(minPitch, math.min(letterPitch, room / restKeys));
    return OskStripRowPlan._(
      pitch: pitch,
      gap: gap,
      keys: room / pitch < atRest ? narrowOrder : order,
    );
  }

  /// The narrowest pitch a key may have.
  static const double minPitch = 34;

  /// A row key's height.
  static const double capHeight = 40;

  /// The keys shown at rest: today's shortcut row.
  static const int atRest = 8;

  /// Eight keys and part of a ninth: the ninth shows that the row scrolls.
  static const double restKeys = 8.4;

  /// Today's shortcut row first (the keys seen at rest are the ones it
  /// had), then the symbols one or two layers deep, then the keys only the
  /// deck and the split board had.
  static const order = OskStripKey.values;

  /// Under eight keys of room the arrows lead, so the edge never cuts
  /// their group.
  static const narrowOrder = [
    OskStripKey.left,
    OskStripKey.up,
    OskStripKey.down,
    OskStripKey.right,
    OskStripKey.ctrl,
    OskStripKey.alt,
    OskStripKey.escape,
    OskStripKey.tab,
    OskStripKey.pipe,
    OskStripKey.tilde,
    OskStripKey.slash,
    OskStripKey.minus,
    OskStripKey.home,
    OskStripKey.end,
    OskStripKey.pageUp,
    OskStripKey.pageDown,
    OskStripKey.delete,
  ];

  /// From one key's left edge to the next.
  final double pitch;

  /// Between two keys, and before the first and after the last.
  final double gap;
  final List<OskStripKey> keys;

  double get capWidth => pitch - gap;

  /// The whole row, with a gap at each end.
  double get contentWidth => keys.length * pitch + gap;

  /// The left edge of the key at [index].
  double capLeft(int index) => gap + index * pitch;
}

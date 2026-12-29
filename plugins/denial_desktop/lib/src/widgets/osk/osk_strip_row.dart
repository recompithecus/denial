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
/// A pure function of the row's width (from the strip's left edge to the
/// toggle), where its first key stands at rest ([start]: the letter rows'
/// edge, or past a leading slot such as the mic), the board's letter pitch
/// and its key gap.
class OskStripRowPlan {
  const OskStripRowPlan._({
    required this.pitch,
    required this.gap,
    required this.start,
    required this.keys,
  });

  factory OskStripRowPlan.of({
    required double width,
    required double letterPitch,
    required double gap,
    required double start,
  }) {
    // The room the keys see at rest, with a gap after the last.
    final room = math.max(0.0, width - start + gap);
    final pitch = math.max(minPitch, math.min(letterPitch, room / restKeys));
    return OskStripRowPlan._(
      pitch: pitch,
      gap: gap,
      start: start,
      keys: room / pitch < atRest ? narrowOrder : order,
    );
  }

  /// Where the row fades, as fractions of its [width]: keys scrolled out
  /// to the left go under the [leading] slot (zero without one) and fade
  /// in over [fade] past it; keys still to come fade over [fade] before
  /// the right edge. At rest the left edge does not fade.
  static OskStripFade fadeAt({
    required double width,
    required double offset,
    required double maxOffset,
    double leading = 0,
    double fade = 20,
  }) {
    final w = math.max(1.0, width);
    double at(double x) => (x / w).clamp(0.0, 1.0).toDouble();
    final scrolled = offset > 1;
    return (
      hiddenTo: scrolled ? at(leading) : 0.0,
      shownFrom: scrolled ? at(leading + fade) : 0.0,
      shownTo: offset < maxOffset - 1 ? at(w - fade) : 1.0,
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

  /// Between two keys, and after the last.
  final double gap;

  /// The first key's left edge at rest.
  final double start;
  final List<OskStripKey> keys;

  double get capWidth => pitch - gap;

  /// The whole row, from the strip's left edge to a gap after the last key.
  double get contentWidth => start + keys.length * pitch;

  /// The left edge of the key at [index], at rest.
  double capLeft(int index) => start + index * pitch;
}

/// A row's fade: transparent up to [hiddenTo], opaque from [shownFrom] to
/// [shownTo], transparent again at the right edge; fractions of its width.
typedef OskStripFade = ({double hiddenTo, double shownFrom, double shownTo});

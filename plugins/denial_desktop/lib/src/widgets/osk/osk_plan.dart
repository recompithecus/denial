import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'package:denial_desktop/src/widgets/osk/osk_cluster.dart';
import 'package:denial_desktop/src/widgets/osk/osk_rows.dart';

/// The tunable values of the split rule, in logical pixels unless named
/// otherwise. Each one is a guess until measured on a phone.
class OskSplitRules {
  const OskSplitRules({
    this.reach = 360,
    this.maxAspect = 1.6,
    this.keyAspect = 1.5,
    this.minPitch = 34,
    this.maxPitch = 64,
    this.minGap = 24,
    this.clusterKeyMin = 40,
    this.clusterKeyMax = 58,
    this.clusterMinColumns = 3,
    this.clusterMaxColumns = 5,
    this.clusterMargin = 12,
    this.floor = 36,
    this.maxShare = 0.65,
    this.edgeInset = 32,
  });

  /// How far one thumb reaches in from the outer edge of its half: the
  /// [edgeInset] edge when split, the panel's padding when whole.
  final double reach;

  /// A full-width key wider than this many times its height splits anyway.
  final double maxAspect;

  /// A split key is this many times as wide as its row is tall.
  final double keyAspect;

  /// The smallest and largest split key pitch (key and gap).
  final double minPitch;
  final double maxPitch;

  /// The smallest gap that still reads as two halves.
  final double minGap;

  /// The narrowest and widest cluster key.
  final double clusterKeyMin;
  final double clusterKeyMax;

  /// With fewer columns than [clusterMinColumns] there is no cluster.
  final int clusterMinColumns;
  final int clusterMaxColumns;

  /// The space between a half and the cluster.
  final double clusterMargin;

  /// The shortest drawn key, the bottom row's.
  final double floor;

  /// The keyboard's share of the view it grows to before only the floor
  /// may take more.
  final double maxShare;

  /// The space between each split half's outer edge and the panel's edge.
  /// A thumb that holds the phone bends badly to a key at the very edge;
  /// 32 lp (5.7 mm on Simon's phone) puts the outer key centres about
  /// 11 mm in. It is space, so it yields after the gap between the halves
  /// and before the keys: down to the panel's side padding, never below.
  /// A whole keyboard keeps the side padding. There is no user setting:
  /// phase 2's per-family width resizing will give the user control.
  final double edgeInset;
}

/// A full-width keyboard, or two halves at the panel's edges.
enum OskFamily { full, split }

/// How far the plan gave way to keep the keys above the floor.
enum OskReflow {
  /// The strip on top, the full bottom padding.
  plain,

  /// The bottom padding at its smallest.
  tightBottom,
}

/// The suggestion strip.
const double oskStripHeight = 52;

/// The row of shortcut keys above the keys, with the gap under it.
const double oskShortcutRowSpace = 52;

/// The space under the keys at its smallest.
const double _tightBottom = 12;

/// The rows of every layer.
const _rowCount = 4;

/// The keys between the halves, aligned to their rows.
class OskCluster {
  const OskCluster({
    required this.left,
    required this.width,
    required this.cellWidth,
    required this.columns,
    required this.rows,
    required this.cells,
    required this.overflow,
  });

  final double left;
  final double width;
  final double cellWidth;
  final int columns;
  final int rows;
  final List<OskClusterCell> cells;

  /// The items with no room in the cluster.
  final List<OskClusterItem> overflow;
}

/// What [oskPlan] decided for a panel of one size.
class OskPlan {
  const OskPlan({
    required this.family,
    required this.reflow,
    required this.compact,
    required this.keyGap,
    required this.rowGap,
    required this.padding,
    required this.keysHeight,
    required this.rowHeight,
    required this.inset,
    required this.pitch,
    required this.shift,
    required this.cluster,
    required this.rowItems,
    required this.toggle,
    required this.shortcutRow,
    required this.floor,
  });

  final OskFamily family;
  final OskReflow reflow;
  final bool compact;
  final double keyGap;
  final double rowGap;

  /// Around the keys, under the strip.
  final EdgeInsets padding;

  /// The panel less the strip.
  final double keysHeight;

  /// The bottom row's height; the others are [oskTallRow] times taller.
  final double rowHeight;

  /// Each key cap is drawn this much in from its row's top and bottom, so
  /// the drawn gap between rows is twice the gap between keys.
  final double inset;

  /// From one key's left edge to the next in a row of letters.
  final double pitch;

  /// How far the right half moves right of where an unsplit row puts it.
  final double shift;
  final OskCluster? cluster;

  /// The shortcut row's items in a split keyboard: the cluster's overflow,
  /// or the whole preset after the preset switch when there is no cluster.
  /// Empty for a full-width keyboard, whose shortcut row is fixed.
  final List<OskClusterItem> rowItems;

  /// The strip shows the key that shows and hides the shortcut row.
  final bool toggle;

  /// The shortcut row shows above the keys.
  final bool shortcutRow;

  /// The floor this plan was made for.
  final double floor;

  bool get split => family == OskFamily.split;

  /// The bottom row's drawn height, the shortest key.
  double get drawn => rowHeight - 2 * inset;

  bool get belowFloor => drawn < floor - 0.01;
}

/// The keys' plan for a panel of [panel] size: the strip, [strip] tall,
/// on top, and the keys under it.
///
/// The panel splits when a thumb at one edge cannot reach the middle, or
/// when full-width keys would turn into flat slabs, and the halves still
/// keep [OskSplitRules.minPitch]. [family] keeps the decision made at
/// another size. A split keyboard shows [items] in a cluster between its
/// halves where they fit, and the rest in the shortcut row while
/// [shortcuts]. When the keys would be drawn shorter than the floor, the
/// bottom padding gives way first.
OskPlan oskPlan(
  Size panel, {
  required List<OskClusterItem> items,
  Map<OskClusterItem, OskClusterAnchor> anchors = const {},
  OskSplitRules rules = const OskSplitRules(),
  double strip = oskStripHeight,
  bool shortcuts = false,
  double safeBottom = 0,
  OskFamily? family,
}) {
  final width = panel.width;
  final height = panel.height;
  final compact = width < 560 || height < 390;
  final keyGap = compact ? 5.0 : 6.0;
  final rowGap = compact ? 6.0 : 7.0;
  final side = compact ? 8.0 : 12.0;
  final inner = width - 2 * side;
  final fullBottom = math.max(safeBottom + 6, compact ? 22.0 : 26.0);
  final tightBottom = math.max(safeBottom + 6, _tightBottom);
  final top = strip > 0 ? 2.0 : (compact ? 10.0 : 14.0);

  // The rule, at the plain layout: does a full-width board work?
  final plain = _rowHeight(height - strip, top, fullBottom, 0, rowGap, compact);
  final fullKey = (inner + keyGap) / 10 - keyGap;
  final wantSplit =
      inner / 2 > rules.reach ||
      (plain > 0 ? fullKey / plain : double.infinity) > rules.maxAspect;
  // The widest split: the halves' outer bounds keep minGap between them,
  // with the edge inset given way down to the side padding.
  final maxPitch = (inner + 2 * keyGap - rules.minGap) / 10.5;
  final canSplit = maxPitch >= rules.minPitch;
  var chosen = family ?? (wantSplit && canSplit ? OskFamily.split : null);
  if (chosen == OskFamily.split && !canSplit) chosen = null;

  final context = _PlanContext(
    rules: rules,
    width: width,
    height: height,
    strip: strip,
    compact: compact,
    keyGap: keyGap,
    rowGap: rowGap,
    side: side,
    inner: inner,
    top: top,
    maxPitch: maxPitch,
    family: chosen ?? OskFamily.full,
    items: items,
    anchors: anchors,
    shortcuts: shortcuts,
  );
  // The first reflow whose keys reach the floor.
  final relaxed = context.attempt(OskReflow.plain, fullBottom);
  if (!relaxed.belowFloor) return relaxed;
  return context.attempt(OskReflow.tightBottom, tightBottom);
}

/// The bottom row's height in [keys], under [top] and [shortcutRow], over
/// [bottom].
double _rowHeight(
  double keys,
  double top,
  double bottom,
  double shortcutRow,
  double rowGap,
  bool compact,
) {
  final units = _rowCount + (_rowCount - 1) * (oskTallRow - 1);
  final cap = compact ? 78.0 : 88.0;
  return ((keys - top - bottom - shortcutRow - rowGap * (_rowCount - 1)) /
          units)
      .clamp(0.0, cap)
      .toDouble();
}

class _PlanContext {
  const _PlanContext({
    required this.rules,
    required this.width,
    required this.height,
    required this.strip,
    required this.compact,
    required this.keyGap,
    required this.rowGap,
    required this.side,
    required this.inner,
    required this.top,
    required this.maxPitch,
    required this.family,
    required this.items,
    required this.anchors,
    required this.shortcuts,
  });

  final OskSplitRules rules;
  final double width;
  final double height;
  final double strip;
  final bool compact;
  final double keyGap;
  final double rowGap;
  final double side;
  final double inner;
  final double top;
  final double maxPitch;
  final OskFamily family;
  final List<OskClusterItem> items;
  final Map<OskClusterItem, OskClusterAnchor> anchors;
  final bool shortcuts;

  OskPlan attempt(OskReflow reflow, double bottom) {
    final keysHeight = math.max(0.0, height - strip);
    final inset = math.max(0.0, (2 * keyGap - rowGap) / 2);
    var pitch = (inner + keyGap) / 10;
    var shift = 0.0;
    var edge = side;
    OskCluster? cluster;
    if (family == OskFamily.split) {
      final unshared = _rowHeight(keysHeight, top, bottom, 0, rowGap, compact);
      // The reach counts from the half's outer edge, the inset edge.
      final reachPitch = (rules.reach + keyGap) / 5.5;
      pitch = math.min(
        (unshared * rules.keyAspect + keyGap).clamp(
          rules.minPitch,
          math.max(rules.minPitch, math.min(rules.maxPitch, reachPitch)),
        ),
        maxPitch,
      );
      edge = _edge(pitch);
      shift = width - 2 * edge - (10 * pitch - keyGap);
      cluster = _cluster(pitch, shift, edge);
    }
    final rowItems = family == OskFamily.full
        ? const <OskClusterItem>[]
        : cluster?.overflow ?? [OskClusterItem.presetSwitch, ...items];
    final toggle = family == OskFamily.full || rowItems.isNotEmpty;
    final shortcutRow = toggle && shortcuts;
    final rowHeight = _rowHeight(
      keysHeight,
      top,
      bottom,
      shortcutRow ? oskShortcutRowSpace : 0,
      rowGap,
      compact,
    );
    return OskPlan(
      family: family,
      reflow: reflow,
      compact: compact,
      keyGap: keyGap,
      rowGap: rowGap,
      padding: EdgeInsets.fromLTRB(edge, top, edge, bottom),
      keysHeight: keysHeight,
      rowHeight: rowHeight,
      inset: inset,
      pitch: pitch,
      shift: shift,
      cluster: cluster,
      rowItems: rowItems,
      toggle: toggle,
      shortcutRow: shortcutRow,
      floor: rules.floor,
    );
  }

  /// The space outside each half at [pitch]: [OskSplitRules.edgeInset]
  /// while the halves keep [OskSplitRules.minGap] between their outer
  /// bounds, then less, down to the side padding. The gap and the cluster
  /// give way first, the inset next, and the keys last.
  double _edge(double pitch) {
    final room = (width + 2 * keyGap - rules.minGap - 10.5 * pitch) / 2;
    return room.clamp(side, math.max(side, rules.edgeInset)).toDouble();
  }

  /// What fits between the halves, aligned to their rows.
  OskCluster? _cluster(double pitch, double shift, double edge) {
    final gapLeft = edge + 5.5 * pitch - keyGap;
    final gapRight = edge + 5 * pitch + shift;
    final room = gapRight - gapLeft - 2 * rules.clusterMargin;
    final columns = math.min(
      rules.clusterMaxColumns,
      ((room + keyGap) / (rules.clusterKeyMin + keyGap)).floor(),
    );
    if (columns < rules.clusterMinColumns) return null;
    final cellWidth = math.min(
      rules.clusterKeyMax,
      (room + keyGap) / columns - keyGap,
    );
    final width = columns * (cellWidth + keyGap) - keyGap;
    final arrangement = oskArrangeCluster(
      columns,
      _rowCount,
      items,
      anchors: anchors,
    );
    return OskCluster(
      left: (gapLeft + gapRight) / 2 - width / 2,
      width: width,
      cellWidth: cellWidth,
      columns: columns,
      rows: _rowCount,
      cells: arrangement.cells,
      overflow: arrangement.overflow,
    );
  }
}

/// The automatic size of a sheet keyboard in a [view], less its handle:
/// its family, chosen once at the starting height, and its height.
class OskSheetSize {
  const OskSheetSize(this.family, this.height);

  final OskFamily family;
  final double height;
}

/// The app above the keyboard keeps at least one line of its text field.
const double oskAppMinimum = 48;

/// Starts at Denial's sheet height: the keys take 30% of the view, 40% of a
/// wide one, up to [keysMax], with the strip and, in a tall view, the
/// shortcut row on top. It grows until the keys reach the floor, while it
/// stays within [OskSplitRules.maxShare] of the view; past that, it takes
/// the least height that keeps the floor with any reflow. The app keeps
/// [oskAppMinimum] and [handle].
OskSheetSize oskSheetSize(
  Size view, {
  required List<OskClusterItem> items,
  Map<OskClusterItem, OskClusterAnchor> anchors = const {},
  OskSplitRules rules = const OskSplitRules(),
  required double handle,
  required double keysMax,
  bool shortcuts = false,
}) {
  if (view.width <= 0 || view.height <= 0) {
    return const OskSheetSize(OskFamily.full, 0);
  }
  final wide = view.width > view.height;
  double start(bool row) => math.min(
    (view.height * (wide ? 0.4 : 0.3)).clamp(0.0, keysMax) +
        (row && !wide ? oskShortcutRowSpace : 0) +
        oskStripHeight,
    view.height - handle,
  );
  OskPlan at(double height, OskFamily? family) => oskPlan(
    Size(view.width, height),
    items: items,
    anchors: anchors,
    rules: rules,
    shortcuts: shortcuts,
    family: family,
  );
  final first = start(false);
  final family = at(first, null).family;
  final maxHeight = math.max(0.0, view.height - oskAppMinimum - handle);
  final base = math.min(start(at(first, family).shortcutRow), maxHeight);
  final comfort = _least(base, maxHeight, (h) {
    final plan = at(h, family);
    return plan.reflow == OskReflow.plain && !plan.belowFloor;
  });
  final floor = _least(0, maxHeight, (h) => !at(h, family).belowFloor);
  final target = comfort != null && comfort <= view.height * rules.maxShare
      ? comfort
      : floor ?? maxHeight;
  final height = math.min(math.max(base, target), maxHeight);
  return OskSheetSize(
    family,
    math.max(height, math.min(floor ?? maxHeight, maxHeight)),
  );
}

/// The least whole height in [low, high] where [ok] holds, or null; more
/// height never hurts the keys.
double? _least(double low, double high, bool Function(double) ok) {
  var lo = math.max(0, low.floor());
  var hi = high.floor();
  if (hi < lo || !ok(hi.toDouble())) return null;
  if (ok(lo.toDouble())) return lo.toDouble();
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (ok(mid.toDouble())) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return hi.toDouble();
}

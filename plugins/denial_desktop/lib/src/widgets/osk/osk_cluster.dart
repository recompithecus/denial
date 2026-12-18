import 'package:denial_flutter_sdk/settings.dart' show ShellOskClusterPreset;

import 'package:denial_desktop/src/widgets/osk/osk_keys.dart';
import 'package:denial_desktop/src/widgets/osk/osk_rows.dart';

/// A group of keys that moves whole: into a split keyboard's cluster, or,
/// where the cluster has no room for it, into the shortcut row.
enum OskClusterItem {
  /// The key that switches the cluster's preset. It is in every cluster,
  /// at the top left, and leads the shortcut row when there is no cluster.
  presetSwitch([OskClusterKeys.clusterSwitch]),

  /// Up over Left, Down and Right; in a line in the shortcut row.
  arrows([OskKeys.left, OskKeys.up, OskKeys.down, OskKeys.right]),
  mods([OskKeys.ctrl, OskKeys.alt]),
  escTab([OskKeys.escape, OskKeys.tab]),
  homeEnd([OskKeys.home, OskKeys.end]),
  page([OskKeys.pageUp, OskKeys.pageDown]),
  delete([OskKeys.delete]),
  superKey([OskKeys.superKey]),
  language([OskClusterKeys.language]),
  clipboard([OskClusterKeys.cut, OskClusterKeys.copy, OskClusterKeys.paste]),
  undo([OskClusterKeys.undo, OskClusterKeys.redo]),
  selectAll([OskClusterKeys.selectAll]),

  /// Digits as on a calculator; in a line in the shortcut row.
  numpad([
    ...OskClusterKeys.digits,
    OskClusterKeys.comma,
    OskClusterKeys.period,
  ]);

  const OskClusterItem(this.keys);

  /// Every key of the item.
  final List<OskKeySpec> keys;

  /// The item's keys in the one-line shortcut row.
  List<OskKeySpec> get rowKeys => switch (this) {
    numpad => [...OskClusterKeys.digits.skip(1), OskClusterKeys.digits.first],
    _ => keys,
  };

  bool get isBlock => this == arrows || this == numpad;
}

/// The side of the cluster a block keeps to.
enum OskClusterAnchor { left, centre, right }

/// The items of [preset], most wanted first: an item that does not fit
/// goes to the shortcut row, and the ones after it may still fit.
List<OskClusterItem> oskClusterItems(ShellOskClusterPreset preset) =>
    switch (preset) {
      ShellOskClusterPreset.dpad => const [
        OskClusterItem.arrows,
        OskClusterItem.mods,
        OskClusterItem.escTab,
        OskClusterItem.homeEnd,
        OskClusterItem.delete,
        OskClusterItem.page,
        OskClusterItem.superKey,
        OskClusterItem.language,
      ],
      ShellOskClusterPreset.numpad => const [
        OskClusterItem.numpad,
        OskClusterItem.arrows,
        OskClusterItem.mods,
        OskClusterItem.escTab,
        OskClusterItem.delete,
      ],
      ShellOskClusterPreset.editing => const [
        OskClusterItem.arrows,
        OskClusterItem.clipboard,
        OskClusterItem.undo,
        OskClusterItem.selectAll,
        OskClusterItem.homeEnd,
        OskClusterItem.mods,
        OskClusterItem.escTab,
      ],
    };

/// Where the blocks of [preset] keep to.
Map<OskClusterItem, OskClusterAnchor> oskClusterAnchors(
  ShellOskClusterPreset preset,
) => switch (preset) {
  ShellOskClusterPreset.numpad => const {
    OskClusterItem.numpad: OskClusterAnchor.right,
    OskClusterItem.arrows: OskClusterAnchor.left,
  },
  _ => const {},
};

/// One key of the cluster, in its grid.
class OskClusterCell {
  const OskClusterCell(this.item, this.spec, this.column, this.row);

  final OskClusterItem item;
  final OskKeySpec spec;
  final int column;
  final int row;
}

/// The cluster's keys, and the items that did not fit.
class OskClusterArrangement {
  const OskClusterArrangement(this.cells, this.overflow);

  final List<OskClusterCell> cells;
  final List<OskClusterItem> overflow;
}

/// Lays [items] into a [columns] × [rows] grid. The preset switch takes the
/// top-left cell. Blocks go where they sit lowest and nearest their anchor;
/// a group of keys takes cells in one row, from the bottom row up and from
/// the middle column out. A group that does not fit goes whole to the
/// overflow.
OskClusterArrangement oskArrangeCluster(
  int columns,
  int rows,
  List<OskClusterItem> items, {
  Map<OskClusterItem, OskClusterAnchor> anchors = const {},
}) {
  final free = List.generate(rows, (_) => List.filled(columns, true));
  final cells = <OskClusterCell>[];
  final overflow = <OskClusterItem>[];
  final centre = (columns - 1) / 2;
  if (rows >= 1 && columns >= 1) {
    free[0][0] = false;
    cells.add(
      const OskClusterCell(
        OskClusterItem.presetSwitch,
        OskClusterKeys.clusterSwitch,
        0,
        0,
      ),
    );
  }
  for (final item in items) {
    if (item == OskClusterItem.presetSwitch) continue;
    final placed = item.isBlock
        ? _placeBlock(item, free, anchors[item] ?? OskClusterAnchor.centre)
        : _placeGroup(item, free, centre);
    if (placed == null) {
      overflow.add(item);
      continue;
    }
    for (final cell in placed) {
      free[cell.row][cell.column] = false;
    }
    cells.addAll(placed);
  }
  return OskClusterArrangement(cells, overflow);
}

/// A group in the lowest row with room: three or more keys side by side
/// nearest the middle, one or two flanking it.
List<OskClusterCell>? _placeGroup(
  OskClusterItem item,
  List<List<bool>> free,
  double centre,
) {
  final keys = item.keys;
  final n = keys.length;
  final columns = free.isEmpty ? 0 : free.first.length;
  for (var row = free.length - 1; row >= 0; row--) {
    final List<int> at;
    if (n >= 3) {
      int? best;
      var bestOff = double.infinity;
      for (var c = 0; c + n <= columns; c++) {
        if (!List.generate(n, (d) => free[row][c + d]).every((f) => f)) {
          continue;
        }
        final off = (c + (n - 1) / 2 - centre).abs();
        if (off < bestOff) {
          best = c;
          bestOff = off;
        }
      }
      if (best == null) continue;
      at = List.generate(n, (d) => best! + d);
    } else {
      final order = List.generate(columns, (c) => c)
        ..sort((a, b) {
          final byCentre = (a - centre).abs().compareTo((b - centre).abs());
          return byCentre != 0 ? byCentre : a.compareTo(b);
        });
      final open = order.where((c) => free[row][c]).take(n).toList();
      if (open.length < n) continue;
      at = open..sort();
    }
    return [
      for (var i = 0; i < n; i++) OskClusterCell(item, keys[i], at[i], row),
    ];
  }
  return null;
}

/// A block where it sits lowest, then nearest [anchor].
List<OskClusterCell>? _placeBlock(
  OskClusterItem item,
  List<List<bool>> free,
  OskClusterAnchor anchor,
) {
  final rows = free.length;
  final columns = rows == 0 ? 0 : free.first.length;
  final shape = _blockShape(item, rows);
  if (shape == null) return null;
  final height = shape.length;
  final width = shape.first.length;
  ({int row, int column, double score})? best;
  for (var r = 0; r + height <= rows; r++) {
    for (var c = 0; c + width <= columns; c++) {
      var fits = true;
      for (var dr = 0; dr < height && fits; dr++) {
        for (var dc = 0; dc < width && fits; dc++) {
          if (shape[dr][dc] != null && !free[r + dr][c + dc]) fits = false;
        }
      }
      if (!fits) continue;
      final side = switch (anchor) {
        OskClusterAnchor.left => c.toDouble(),
        OskClusterAnchor.right => (columns - (c + width)).toDouble(),
        OskClusterAnchor.centre => (c + width / 2 - columns / 2).abs(),
      };
      final score = (rows - (r + height)) * 100 + side;
      if (best == null || score < best.score) {
        best = (row: r, column: c, score: score);
      }
    }
  }
  if (best == null) return null;
  return [
    for (var dr = 0; dr < height; dr++)
      for (var dc = 0; dc < width; dc++)
        if (shape[dr][dc] case final spec?)
          OskClusterCell(item, spec, best.column + dc, best.row + dr),
  ];
}

/// The block's keys by row, null where it leaves a cell free.
List<List<OskKeySpec?>>? _blockShape(OskClusterItem item, int rows) {
  if (item == OskClusterItem.arrows) {
    if (rows < 2) return null;
    return const [
      [null, OskKeys.up, null],
      [OskKeys.left, OskKeys.down, OskKeys.right],
    ];
  }
  if (item != OskClusterItem.numpad) return null;
  const d = OskClusterKeys.digits;
  if (rows >= 4) {
    return [
      [d[7], d[8], d[9]],
      [d[4], d[5], d[6]],
      [d[1], d[2], d[3]],
      [OskClusterKeys.comma, d[0], OskClusterKeys.period],
    ];
  }
  if (rows == 3) {
    return [
      [d[7], d[8], d[9], d[0]],
      [d[4], d[5], d[6], OskClusterKeys.comma],
      [d[1], d[2], d[3], OskClusterKeys.period],
    ];
  }
  return null;
}

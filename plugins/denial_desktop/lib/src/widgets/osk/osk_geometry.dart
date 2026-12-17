import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:denial_desktop/src/widgets/osk/osk_keys.dart';
import 'package:denial_desktop/src/widgets/osk/osk_plan.dart';
import 'package:denial_desktop/src/widgets/osk/osk_rows.dart';

part 'osk_split_geometry.dart';

/// A key where it is drawn and where a touch reaches it.
class OskPlacedKey {
  const OskPlacedKey(this.spec, this.rect, this.hit, {this.inCluster = false});

  final OskKeySpec spec;

  /// Where the key is drawn.
  final Rect rect;

  /// Where a touch reaches it: the key with half of each gap around it,
  /// out to the panel's edges for the outer keys.
  final Rect hit;

  /// A key of a split keyboard's cluster.
  final bool inCluster;
}

/// Where a split row's halves end: its left half at [left], its right half
/// from [right], for touches from [top] to [bottom].
class OskSeam {
  const OskSeam(this.top, this.bottom, this.left, this.right);

  final double top;
  final double bottom;
  final double left;
  final double right;
}

class OskGeometry {
  const OskGeometry._(
    this.rows,
    this.shortcuts,
    this.keys,
    this.slideMargin,
    this.size,
    this.pitch,
    this.rowPitch, {
    this.seams = const [],
    this.shift = 0,
  });

  /// [topRow] goes [topRowHeight] tall above the rows. With [sides] the
  /// rows are [sides].keys wide in the middle, and the deck's shortcut keys
  /// stand in blocks three [sides].side keys wide at the edges.
  factory OskGeometry.layout(
    List<OskRowData> data, {
    required Size size,
    required EdgeInsets padding,
    required double keyGap,
    required double rowGap,
    required double rowHeight,
    OskRowData? topRow,
    double topRowHeight = 0,
    ({double keys, double side})? sides,
    bool deckSides = false,
  }) {
    final count = data.length;
    double heightOf(int index) =>
        index == count - 1 ? rowHeight : rowHeight * oskTallRow;
    final top =
        size.height -
        padding.bottom -
        rowGap * (count - 1) -
        List.generate(count, heightOf).fold(0.0, (sum, h) => sum + h);
    final inner = size.width - padding.horizontal;
    final block = sides == null ? 0.0 : sides.side * 3 + keyGap * 2;
    final keysWidth = sides == null
        ? inner
        : math.min(sides.keys, inner - 2 * (block + keyGap * 2));
    final keysLeft = sides == null
        ? padding.left
        : padding.left + (inner - keysWidth) / 2;
    // A touch between a side block and the rows goes to the nearer.
    final leftEdge = sides == null
        ? 0.0
        : (padding.left + block + keysLeft) / 2;
    final rightEdge = sides == null
        ? size.width
        : (keysLeft + keysWidth + size.width - padding.right - block) / 2;

    final blocks = sides == null
        ? null
        : _SideBlocks(
            size: size,
            padding: padding,
            keyGap: keyGap,
            side: sides.side,
            block: block,
            leftEdge: leftEdge,
            rightEdge: rightEdge,
          );

    final rows = <List<OskPlacedKey>>[];
    final shortcuts = <OskPlacedKey>[];
    var y = top;
    for (var index = 0; index < count; index++) {
      final row = data[index];
      final height = heightOf(index);
      final hitTop = index == 0 && topRow == null ? 0.0 : y - rowGap / 2;
      final hitBottom = index == count - 1
          ? size.height
          : y + height + rowGap / 2;
      rows.add(
        _placeRow(
          row.keys,
          left: keysLeft,
          width: keysWidth,
          inset: row.columns > 0
              ? row.sideKeys * (keysWidth + keyGap) / row.columns
              : math.min(row.sideInset, keysWidth * 0.08),
          y: y,
          height: height,
          keyGap: keyGap,
          hit: Rect.fromLTRB(leftEdge, hitTop, rightEdge, hitBottom),
        ),
      );
      if (blocks != null) {
        shortcuts.addAll(
          blocks.beside(
            index,
            y: y,
            height: height,
            hitTop: hitTop,
            hitBottom: hitBottom,
          ),
        );
      }
      y += height + rowGap;
    }
    if (topRow != null) {
      final topY = top - rowGap - topRowHeight;
      final topHitBottom = top - rowGap / 2;
      shortcuts.addAll(
        _placeRow(
          topRow.keys,
          left: deckSides ? keysLeft : padding.left,
          width: deckSides ? keysWidth : inner,
          inset: 0,
          y: topY,
          height: topRowHeight,
          keyGap: keyGap,
          hit: Rect.fromLTRB(
            deckSides ? leftEdge : 0,
            0,
            deckSides ? rightEdge : size.width,
            topHitBottom,
          ),
        ),
      );
      if (blocks != null && deckSides) {
        shortcuts.addAll(
          blocks.besideTop(
            y: topY,
            height: topRowHeight,
            hitBottom: topHitBottom,
          ),
        );
      }
    }
    // A finger must leave its key by a quarter key before it slides on.
    final slideMargin = rows.isEmpty || rows.first.isEmpty
        ? 0.0
        : rows.first.first.rect.width * 0.25;
    final first = rows.isEmpty ? const <OskPlacedKey>[] : rows.first;
    final pitch = first.length < 2
        ? 1.0
        : first[1].rect.left - first[0].rect.left;
    final rowPitch = rows.length < 2 || rows[1].isEmpty || rows[0].isEmpty
        ? rowHeight + rowGap
        : rows[1].first.rect.top - rows[0].first.rect.top;
    final keys = <OskPlacedKey>[for (final row in rows) ...row, ...shortcuts];
    return OskGeometry._(
      rows,
      shortcuts,
      keys,
      slideMargin,
      size,
      pitch,
      rowPitch,
    );
  }

  /// One row of [keys] across [width] from [left], less [inset] each side;
  /// touches reach out to [hit]'s sides and span its height.
  static List<OskPlacedKey> _placeRow(
    List<OskKeySpec> keys, {
    required double left,
    required double width,
    required double inset,
    required double y,
    required double height,
    required double keyGap,
    required Rect hit,
  }) {
    final flex = keys.fold<int>(0, (sum, key) => sum + key.flex);
    final unit = (width - 2 * inset - keyGap * (keys.length - 1)) / flex;
    var x = left + inset;
    final placed = <OskPlacedKey>[];
    for (var column = 0; column < keys.length; column++) {
      final spec = keys[column];
      final keyWidth = unit * spec.flex;
      placed.add(
        OskPlacedKey(
          spec,
          Rect.fromLTWH(x, y, keyWidth, height),
          Rect.fromLTRB(
            column == 0 ? hit.left : x - keyGap / 2,
            hit.top,
            column == keys.length - 1 ? hit.right : x + keyWidth + keyGap / 2,
            hit.bottom,
          ),
        ),
      );
      x += keyWidth + keyGap;
    }
    return placed;
  }

  final List<List<OskPlacedKey>> rows;

  /// A split keyboard's rows' seams, top to bottom; empty when unsplit.
  final List<OskSeam> seams;

  /// How far a split keyboard's right half moved right.
  final double shift;

  /// The shortcut keys, in their row or at the sides.
  final List<OskPlacedKey> shortcuts;
  final List<OskPlacedKey> keys;
  final double slideMargin;
  final Size size;

  /// From one letter's center to the next, and from row to row.
  final double pitch;
  final double rowPitch;

  /// Where [position] is across the unsplit board that swipes are decoded
  /// on: the right half moves back by [shift], and the gap between the
  /// halves, the cluster with it, narrows to the one key gap it was.
  double toUnsplit(Offset position) {
    if (seams.isEmpty) return position.dx;
    var seam = seams.last;
    if (position.dy < seams.first.top) {
      seam = seams.first;
    } else {
      for (final row in seams) {
        if (position.dy >= row.top && position.dy < row.bottom) {
          seam = row;
          break;
        }
      }
    }
    final x = position.dx;
    if (x <= seam.left) return x;
    if (x >= seam.right) return x - shift;
    final gap = seam.right - shift - seam.left;
    return seam.left + (x - seam.left) / (seam.right - seam.left) * gap;
  }

  OskPlacedKey? keyAt(Offset position) {
    for (final key in shortcuts) {
      if (key.hit.contains(position)) return key;
    }
    for (final row in rows) {
      if (row.isEmpty) continue;
      final band = row.first.hit;
      if (position.dy < band.top || position.dy >= band.bottom) continue;
      for (final key in row) {
        if (position.dx >= key.hit.left && position.dx < key.hit.right) {
          return key;
        }
      }
    }
    return null;
  }
}

/// The deck's wings: shortcut keys in blocks at its sides, [block] wide,
/// beside the rows that end at [leftEdge] and start at [rightEdge].
class _SideBlocks {
  const _SideBlocks({
    required this.size,
    required this.padding,
    required this.keyGap,
    required this.side,
    required this.block,
    required this.leftEdge,
    required this.rightEdge,
  });

  final Size size;
  final EdgeInsets padding;
  final double keyGap;

  /// One side key's width.
  final double side;
  final double block;
  final double leftEdge;
  final double rightEdge;

  /// The side keys of row [index].
  List<OskPlacedKey> beside(
    int index, {
    required double y,
    required double height,
    required double hitTop,
    required double hitBottom,
  }) {
    final leftKeys = switch (index) {
      0 => const [OskKeys.tab],
      1 => const [OskKeys.ctrl],
      2 => const [OskKeys.alt],
      _ => const [OskKeys.superKey],
    };
    final (rightKeys, rightInset) = switch (index) {
      0 => (const [OskKeys.home, OskKeys.end], 0.0),
      1 => (const [OskKeys.pageUp, OskKeys.pageDown], 0.0),
      2 => (const [OskKeys.up], side + keyGap),
      _ => (const [OskKeys.left, OskKeys.down, OskKeys.right], 0.0),
    };
    return [
      ...OskGeometry._placeRow(
        leftKeys,
        left: padding.left,
        width: block,
        inset: 0,
        y: y,
        height: height,
        keyGap: keyGap,
        hit: Rect.fromLTRB(0, hitTop, leftEdge, hitBottom),
      ),
      ...OskGeometry._placeRow(
        rightKeys,
        left: size.width - padding.right - block,
        width: block,
        inset: rightInset,
        y: y,
        height: height,
        keyGap: keyGap,
        hit: Rect.fromLTRB(rightEdge, hitTop, size.width, hitBottom),
      ),
    ];
  }

  /// Esc and Delete at the ends of the deck's top row.
  List<OskPlacedKey> besideTop({
    required double y,
    required double height,
    required double hitBottom,
  }) => [
    ...OskGeometry._placeRow(
      const [OskKeys.escape],
      left: padding.left,
      width: block,
      inset: 0,
      y: y,
      height: height,
      keyGap: keyGap,
      hit: Rect.fromLTRB(0, 0, leftEdge, hitBottom),
    ),
    ...OskGeometry._placeRow(
      const [OskKeys.delete],
      left: size.width - padding.right - block,
      width: block,
      inset: 0,
      y: y,
      height: height,
      keyGap: keyGap,
      hit: Rect.fromLTRB(rightEdge, 0, size.width, hitBottom),
    ),
  ];
}

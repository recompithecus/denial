import 'dart:ui' show lerpDouble;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Where the drawer's grid puts its tiles, in the list's viewport.
@immutable
class DrawerGridMetrics {
  const DrawerGridMetrics({
    required this.viewport,
    required this.padding,
    required this.columns,
    required this.tileHeight,
    required this.columnGap,
    required this.rowGap,
    this.rightToLeft = false,
    this.fromBottom = false,
  });

  final Size viewport;
  final EdgeInsets padding;
  final int columns;
  final double tileHeight;
  final double columnGap;
  final double rowGap;
  final bool rightToLeft;

  /// The first row is the lowest and the list runs up from it, as a search's
  /// does; [padding]'s bottom is then what comes before the grid.
  final bool fromBottom;

  /// The tile at [index] with the list scrolled by [scroll].
  Rect tileAt(int index, {double scroll = 0}) {
    final width =
        (viewport.width - padding.horizontal - columnGap * (columns - 1)) /
        columns;
    final column = rightToLeft
        ? columns - 1 - index % columns
        : index % columns;
    final along = (index ~/ columns) * (tileHeight + rowGap) - scroll;
    return Rect.fromLTWH(
      padding.left + column * (width + columnGap),
      fromBottom
          ? viewport.height - padding.bottom - tileHeight - along
          : padding.top + along,
      width,
      tileHeight,
    );
  }

  bool shows(Rect tile) => tile.bottom > 0 && tile.top < viewport.height;

  /// Past the screen's far end: no later tile shows either.
  bool isBeyond(Rect tile) =>
      fromBottom ? tile.bottom <= 0 : tile.top >= viewport.height;
}

/// A tile that shrinks away where it was.
@immutable
class DrawerLeavingTile<T> {
  const DrawerLeavingTile(this.item, this.rect, this._scale);

  final T item;
  final Rect rect;
  final double _scale;
}

typedef _Start = ({Offset offset, double scale});

/// The drawer's tiles from one search to the next: those that stay slide to
/// their new place, those it no longer finds shrink away and new ones grow
/// in. A search typed before the last one settled carries on from where the
/// tiles are.
///
/// Tiles only move and scale, so they are painted into the list's one
/// picture; fading each would composite every one of them through a layer.
class DrawerReflow<T> {
  DrawerReflow({required this.progress, required this.idOf});

  /// From 0, where the tiles were, to 1, where they go.
  final Animation<double> progress;
  final Object Function(T item) idOf;

  static const _growing = Interval(0.1, 1, curve: Curves.easeOutCubic);
  static const _shrinking = Interval(0, 0.6, curve: Curves.easeInOut);

  Map<Object, _Start> _starts = const {};

  List<DrawerLeavingTile<T>> get leaving => _leaving;
  List<DrawerLeavingTile<T>> _leaving = const [];

  /// How far the tile of [id] is from its place in the grid.
  Offset offsetOf(Object id) {
    final start = _starts[id];
    if (start == null) return Offset.zero;
    return start.offset * (1 - Curves.easeOutCubic.transform(progress.value));
  }

  double scaleOf(Object id) {
    final start = _starts[id];
    if (start == null) return 1;
    return lerpDouble(start.scale, 1, _growing.transform(progress.value))!;
  }

  double leavingScale(DrawerLeavingTile<T> tile) =>
      tile._scale * (1 - _shrinking.transform(progress.value));

  /// The list showed [from] in [was], scrolled by [scroll], and shows [to] in
  /// [metrics] from its start. The caller restarts [progress] from 0.
  void start({
    required List<T> from,
    required List<T> to,
    required DrawerGridMetrics was,
    required DrawerGridMetrics metrics,
    required double scroll,
  }) {
    // What is on screen now, wherever the last change has brought it.
    final shown = <Object, DrawerLeavingTile<T>>{
      for (final tile in _leaving)
        if (leavingScale(tile) case final scale when scale > 0)
          idOf(tile.item): DrawerLeavingTile(tile.item, tile.rect, scale),
    };
    for (var index = 0; index < from.length; index += 1) {
      final cell = was.tileAt(index, scroll: scroll);
      // Beyond the screen nothing follows that shows, but for a tile still on
      // its way there.
      if (_starts.isEmpty && was.isBeyond(cell)) break;
      final id = idOf(from[index]);
      final rect = cell.shift(offsetOf(id));
      if (was.shows(rect)) {
        shown[id] = DrawerLeavingTile(from[index], rect, scaleOf(id));
      }
    }

    final starts = <Object, _Start>{};
    for (var index = 0; index < to.length; index += 1) {
      final cell = metrics.tileAt(index);
      if (!metrics.shows(cell)) break;
      final id = idOf(to[index]);
      final was = shown.remove(id);
      starts[id] = was == null
          ? (offset: Offset.zero, scale: 0)
          : (offset: was.rect.topLeft - cell.topLeft, scale: was._scale);
    }
    _starts = starts;
    _leaving = List.unmodifiable(shown.values);
  }

  /// Every tile is in its place.
  void settle() {
    _starts = const {};
    _leaving = const [];
  }
}

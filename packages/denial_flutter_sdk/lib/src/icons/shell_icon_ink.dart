import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'shell_icon_outline.dart';

// Whether a theme's drawing can be seen: one that is read but shows nothing,
// or only faint parts, would hide what a button does, so it counts as missing. It is
// worked out from the shapes, not from a picture of them, and the apps have
// the same rule in `icon_ink.rs`; `theme_icons/blank` holds both.

const double _grid = 24;

/// A part fainter than this is only seen beside a stronger one.
const double faintestIconOpacity = 0.5;

/// Lines across the grid, a quarter of a unit apart, that look for a fill.
const int _across = 96;

/// A fill that covers less than this of every line is nothing.
const double _least = 1e-6;

/// Whether a stroke [width] wide along any of [lines] meets the grid.
bool strokeLeavesInk(List<ShellIconLine> lines, double width) {
  for (final (:points, :closed) in lines) {
    final joined = closed || points.length == 1;
    for (var i = joined ? 0 : 1; i < points.length; i++) {
      final before = points[(i + points.length - 1) % points.length];
      if (_fromGrid(before, points[i]) < width / 2) return true;
    }
  }
  return false;
}

/// Whether [lines] filled by the nonzero rule cover any of the grid.
bool fillLeavesInk(List<ShellIconLine> lines) =>
    _covers(lines, (at) => at) || _covers(lines, (at) => Offset(at.dy, at.dx));

/// How far the line from [a] to [b] lies from the grid; 0 on it.
double _fromGrid(Offset a, Offset b) {
  final way = b - a;
  // What part of the way lies between the grid's sides.
  var from = 0.0, to = 1.0;
  var beside = false;
  for (final (at, way) in [(a.dx, way.dx), (a.dy, way.dy)]) {
    if (way == 0) {
      beside = beside || at < 0 || at > _grid;
      continue;
    }
    final one = -at / way, two = (_grid - at) / way;
    from = math.max(from, math.min(one, two));
    to = math.min(to, math.max(one, two));
  }
  if (!beside && from <= to) return 0;
  double outside(Offset at) => Offset(
    at.dx - at.dx.clamp(0, _grid),
    at.dy - at.dy.clamp(0, _grid),
  ).distance;
  double corner(Offset at) {
    final toward = at - a;
    final along = way.distanceSquared == 0
        ? 0.0
        : ((toward.dx * way.dx + toward.dy * way.dy) / way.distanceSquared)
              .clamp(0.0, 1.0);
    return (a + way * along - at).distance;
  }

  return [
    outside(a),
    outside(b),
    for (final at in const [
      Offset.zero,
      Offset(_grid, 0),
      Offset(0, _grid),
      Offset(_grid, _grid),
    ])
      corner(at),
  ].reduce(math.min);
}

/// Whether [lines] cover any of the lines across the grid, the way [turn]
/// lays it.
bool _covers(List<ShellIconLine> lines, Offset Function(Offset) turn) {
  const apart = _grid / _across;
  final crossed = List.generate(_across, (_) => <(double, int)>[]);
  int row(double y) => (y / apart - 0.5).ceil().clamp(0, _across);
  for (final (:points, closed: _) in lines) {
    for (var i = 0; i < points.length; i++) {
      final a = turn(points[i]), b = turn(points[(i + 1) % points.length]);
      final last = row(math.max(a.dy, b.dy));
      for (var at = row(math.min(a.dy, b.dy)); at < last; at++) {
        final y = (at + 0.5) * apart;
        final x = a.dx + (b.dx - a.dx) * (y - a.dy) / (b.dy - a.dy);
        crossed[at].add((x, a.dy < b.dy ? 1 : -1));
      }
    }
  }
  for (final crossings in crossed) {
    crossings.sort((a, b) => a.$1.compareTo(b.$1));
    var winding = 0;
    var covered = 0.0;
    for (var i = 0; i + 1 < crossings.length; i++) {
      winding += crossings[i].$2;
      if (winding == 0) continue;
      covered +=
          crossings[i + 1].$1.clamp(0, _grid) - crossings[i].$1.clamp(0, _grid);
    }
    if (covered > _least) return true;
  }
  return false;
}

import 'dart:math' as math;
import 'dart:ui' show Offset;

/// A line of points, one shape's or one subpath's; [closed] joins its ends.
typedef ShellIconLine = ({List<Offset> points, bool closed});

/// How far a flattened curve may lie from the curve, in units of the 24
/// grid: a fiftieth of a pixel at 48.
const double _tolerance = 0.012;

/// The angle one step along a circle of [radius] may turn.
double _step(double radius) =>
    2 * math.acos(1 - _tolerance / math.max(radius, 4 * _tolerance));

/// The points of an SVG path [commands] describes, its curves as short
/// lines. An arc's radii may be too small for its ends, as SVG has it.
List<ShellIconLine> flattened(List<(String, List<double>)> commands) {
  final lines = <ShellIconLine>[];
  var points = <Offset>[];
  var drawn = false;
  void end({required bool closed}) {
    // A move alone draws nothing; a line to where it stands draws a dot.
    if (drawn || closed) lines.add((points: points, closed: closed));
    drawn = false;
  }

  var at = Offset.zero, start = Offset.zero;
  // The last curve's control point, for S and T.
  Offset? cubic, quadratic;
  void line(Offset to) {
    points.add(at = to);
    drawn = true;
  }

  void curve(Offset a, Offset b, Offset to) {
    final from = at;
    final bend = math.max(
      (from - a * 2 + b).distance,
      (a - b * 2 + to).distance,
    );
    final steps = math.max(1, math.sqrt(0.75 * bend / _tolerance).ceil());
    for (var i = 1; i <= steps; i++) {
      final t = i / steps, u = 1 - t;
      line(
        i == steps
            ? to
            : from * (u * u * u) +
                  a * (3 * u * u * t) +
                  b * (3 * u * t * t) +
                  to * (t * t * t),
      );
    }
  }

  for (final (letter, n) in commands) {
    final kind = letter.toUpperCase();
    final relative = letter != kind;
    if (kind == 'Z') {
      end(closed: true);
      points = [at = start];
      cubic = quadratic = null;
      continue;
    }
    final step = switch (kind) {
      'H' || 'V' => 1,
      'M' || 'L' || 'T' => 2,
      'S' || 'Q' => 4,
      'C' => 6,
      _ => 7,
    };
    for (var i = 0; i < n.length; i += step) {
      final from = at;
      Offset pair(int of) =>
          Offset(n[i + of], n[i + of + 1]) + (relative ? from : Offset.zero);
      Offset? nextCubic, nextQuadratic;
      switch (kind) {
        case 'M' when i == 0:
          end(closed: false);
          points = [at = start = pair(0)];
        case 'M' || 'L':
          line(pair(0));
        case 'H':
          line(Offset(n[i] + (relative ? from.dx : 0), from.dy));
        case 'V':
          line(Offset(from.dx, n[i] + (relative ? from.dy : 0)));
        case 'C':
          curve(pair(0), nextCubic = pair(2), pair(4));
        case 'S':
          curve(from * 2 - (cubic ?? from), nextCubic = pair(0), pair(2));
        case 'Q' || 'T':
          final control = nextQuadratic = kind == 'Q'
              ? pair(0)
              : from * 2 - (quadratic ?? from);
          final to = pair(kind == 'Q' ? 2 : 0);
          curve(
            from + (control - from) * (2 / 3),
            to + (control - to) * (2 / 3),
            to,
          );
        default:
          _arc(
            from,
            pair(5),
            Offset(n[i].abs(), n[i + 1].abs()),
            n[i + 2] * math.pi / 180,
            large: n[i + 3] == 1,
            clockwise: n[i + 4] == 1,
          ).forEach(line);
      }
      cubic = nextCubic;
      quadratic = nextQuadratic;
    }
  }
  end(closed: false);
  return lines;
}

/// The points after [from] on an SVG arc, by the conversion SVG's own
/// implementation notes give (F.6.5).
List<Offset> _arc(
  Offset from,
  Offset to,
  Offset radii,
  double turn, {
  required bool large,
  required bool clockwise,
}) {
  var rx = radii.dx, ry = radii.dy;
  if (from == to) return const [];
  if (rx == 0 || ry == 0) return [to];
  final cos = math.cos(turn), sin = math.sin(turn);
  final half = (from - to) / 2;
  final x = cos * half.dx + sin * half.dy, y = cos * half.dy - sin * half.dx;
  final reach = x * x / (rx * rx) + y * y / (ry * ry);
  if (reach > 1) {
    rx *= math.sqrt(reach);
    ry *= math.sqrt(reach);
  }
  final a = rx * rx * y * y + ry * ry * x * x;
  final scale =
      math.sqrt(math.max(0, (rx * rx * ry * ry - a) / a)) *
      (large == clockwise ? -1 : 1);
  final cx = scale * rx * y / ry, cy = -scale * ry * x / rx;
  final middle =
      (from + to) / 2 + Offset(cos * cx - sin * cy, sin * cx + cos * cy);
  final first = math.atan2((y - cy) / ry, (x - cx) / rx);
  var sweep = math.atan2((-y - cy) / ry, (-x - cx) / rx) - first;
  if (clockwise && sweep < 0) sweep += 2 * math.pi;
  if (!clockwise && sweep > 0) sweep -= 2 * math.pi;
  final steps = math.max(1, (sweep.abs() / _step(math.max(rx, ry))).ceil());
  return [
    for (var i = 1; i < steps; i++)
      () {
        final angle = first + sweep * i / steps;
        final px = rx * math.cos(angle), py = ry * math.sin(angle);
        return middle + Offset(cos * px - sin * py, sin * px + cos * py);
      }(),
    to,
  ];
}

/// The outlines of [line] drawn [width] wide with round ends and joins. All
/// run clockwise as seen, holes the other way, and what they enclose is
/// never less than nothing: filled together by the nonzero rule they are
/// what the stroke covers.
List<List<Offset>> stroked(ShellIconLine line, double width) {
  final half = width / 2;
  final points = <Offset>[];
  for (final point in line.points) {
    if (points.isEmpty || (point - points.last).distance > 1e-4) {
      points.add(point);
    }
  }
  final closed = line.closed && points.length > 2;
  if (closed && (points.first - points.last).distance <= 1e-4) {
    points.removeLast();
  }
  if (points.length == 1) {
    return [_turn(points.single, const Offset(0, -1), 2 * math.pi, half)];
  }
  final back = points.reversed.toList();
  if (closed) return [_side(points, half, true), _side(back, half, true)];
  Offset end(List<Offset> p) => _left(p[p.length - 2], p.last);
  return [
    [
      ..._side(points, half, false),
      ..._turn(points.last, end(points), math.pi, half),
      ..._side(back, half, false),
      ..._turn(back.last, end(back), math.pi, half),
    ],
  ];
}

/// The unit normal to the left of the way from [a] to [b], y down.
Offset _left(Offset a, Offset b) {
  final way = (b - a) / (b - a).distance;
  return Offset(way.dy, -way.dx);
}

/// Points round [centre], clockwise as seen from its [normal], [angle] on.
List<Offset> _turn(Offset centre, Offset normal, double angle, double radius) {
  final steps = math.max(1, (angle / _step(radius)).ceil());
  final first = math.atan2(normal.dy, normal.dx);
  return [
    for (var i = 0; i <= steps; i++)
      centre + Offset.fromDirection(first + angle * i / steps, radius),
  ];
}

/// The left edge of the stroke along [points].
List<Offset> _side(List<Offset> points, double half, bool closed) {
  final count = points.length;
  final edge = <Offset>[];
  if (!closed) edge.add(points[0] + _left(points[0], points[1]) * half);
  for (var i = closed ? 0 : 1; i < (closed ? count : count - 1); i++) {
    final before = points[(i + count - 1) % count];
    final point = points[i];
    final after = points[(i + 1) % count];
    final a = _left(before, point), b = _left(point, after);
    final cross = a.dx * b.dy - a.dy * b.dx;
    final dot = a.dx * b.dx + a.dy * b.dy;
    final angle = math.atan2(cross, dot);
    if (angle > 0 || dot < -0.999) {
      // The outside of the bend, rounded.
      edge.addAll(_turn(point, a, angle.abs(), half));
      continue;
    }
    // The inside: where the two edges cross, or through the point where a
    // side is too short to reach there.
    final reach = half * math.tan(-angle / 2);
    final shortest = math.min(
      (point - before).distance,
      (after - point).distance,
    );
    if (reach <= shortest) {
      edge.add(point + (a + b) * (half / (1 + dot)));
    } else {
      edge
        ..add(point + a * half)
        ..add(point)
        ..add(point + b * half);
    }
  }
  if (!closed) {
    edge.add(points.last + _left(points[count - 2], points.last) * half);
  }
  return edge;
}

/// The outlines of [lines] filled by the nonzero rule, turned so that
/// what they enclose counts as a stroke's does.
List<List<Offset>> filled(List<ShellIconLine> lines) {
  var area = 0.0;
  for (final (:points, closed: _) in lines) {
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = points[(i + 1) % points.length];
      area += a.dx * b.dy - b.dx * a.dy;
    }
  }
  return [
    for (final (:points, closed: _) in lines)
      if (points.length > 2) area < 0 ? points.reversed.toList() : points,
  ];
}

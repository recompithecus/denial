// What a stroke covers, as outlines: the shell fills these, and never strokes.
import 'dart:math' as math;

import 'package:denial_flutter_sdk/src/icons/shell_icon_outline.dart';
import 'package:flutter_test/flutter_test.dart';

/// The area [outlines] enclose, clockwise as seen counting for more.
double area(List<List<Offset>> outlines) {
  var sum = 0.0;
  for (final points in outlines) {
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = points[(i + 1) % points.length];
      sum += (a.dx * b.dy - b.dx * a.dy) / 2;
    }
  }
  return sum;
}

/// How often [outlines] go round [point].
int winding(List<List<Offset>> outlines, Offset point) {
  var sum = 0.0;
  for (final points in outlines) {
    for (var i = 0; i < points.length; i++) {
      final a = points[i] - point, b = points[(i + 1) % points.length] - point;
      sum += math.atan2(a.dx * b.dy - a.dy * b.dx, a.dx * b.dx + a.dy * b.dy);
    }
  }
  return (sum / (2 * math.pi)).round();
}

List<List<Offset>> stroke(List<(String, List<double>)> path, double width) => [
  for (final line in flattened(path)) ...stroked(line, width),
];

void main() {
  test('a line has round ends', () {
    final line = stroke([
      ('M', [4, 12]),
      ('H', [20]),
    ], 2);
    expect(area(line), closeTo(32 + math.pi, 0.05));
    expect(winding(line, const Offset(3.2, 12)), 1);
    expect(winding(line, const Offset(3.2, 11.2)), 0);
  });

  test('a dot is a disc, and a move is nothing', () {
    for (final to in [0.0, 0.01]) {
      final dot = stroke([
        ('M', [12, 20]),
        ('h', [to]),
      ], 2);
      expect(area(dot), closeTo(math.pi, 0.08));
    }
    expect(
      stroke([
        ('M', [12, 20]),
      ], 2),
      isEmpty,
    );
  });

  test('a circle is a ring', () {
    const circle = [
      ('M', <double>[3, 12]),
      ('A', <double>[9, 9, 0, 1, 1, 21, 12, 9, 9, 0, 1, 1, 3, 12]),
      ('Z', <double>[]),
    ];
    final ring = stroke(circle, 1.75);
    expect(area(ring), closeTo(2 * math.pi * 9 * 1.75, 0.5));
    expect(winding(ring, const Offset(12, 12)), 0);
    expect(winding(ring, const Offset(12, 3)), 1);
    expect(area(filled(flattened(circle))), closeTo(math.pi * 81, 0.6));
  });

  test('nothing a stroke covers cancels out, however it bends', () {
    final random = math.Random(7);
    double some() => random.nextDouble() * 24;
    for (var round = 0; round < 300; round++) {
      final path = <(String, List<double>)>[
        ('M', [some(), some()]),
        for (var i = 0; i < 4; i++)
          switch (random.nextInt(5)) {
            0 => ('L', [some(), some()]),
            1 => ('C', [some(), some(), some(), some(), some(), some()]),
            2 => ('Q', [some(), some(), some(), some()]),
            3 => ('l', [random.nextDouble(), random.nextDouble()]),
            _ => (
              'A',
              [
                some() / 4, some() / 4, some() * 15, //
                random.nextInt(2).toDouble(), random.nextInt(2).toDouble(),
                some(), some(),
              ],
            ),
          },
        if (random.nextBool()) ('Z', const []),
      ];
      final outlines = stroke(path, 1.75);
      final lines = flattened(path);
      double distance(Offset p) {
        var least = double.infinity;
        for (final (:points, :closed) in lines) {
          for (var i = 0; i + (closed ? 0 : 1) < points.length; i++) {
            final a = points[i], b = points[(i + 1) % points.length];
            final way = b - a, from = p - a;
            final along = way.distanceSquared == 0
                ? 0.0
                : ((from.dx * way.dx + from.dy * way.dy) / way.distanceSquared)
                      .clamp(0.0, 1.0);
            least = math.min(least, (from - way * along).distance);
          }
        }
        return least;
      }

      for (var i = 0; i < 40; i++) {
        final point = Offset(some(), some());
        final near = distance(point);
        if ((near - 0.875).abs() < 0.03) continue;
        final times = winding(outlines, point);
        expect(
          times,
          near < 0.875 ? greaterThan(0) : 0,
          reason: '$path $point',
        );
      }
    }
  });

  test('a filled shape counts as a stroke does, either way round', () {
    const square = [Offset(4, 4), Offset(20, 4), Offset(20, 20), Offset(4, 20)];
    final hole = [
      for (final p in square)
        (p - const Offset(12, 12)) / 2 + const Offset(12, 12),
    ].reversed.toList();
    for (final lines in [
      [square, hole],
      [square.reversed.toList(), hole.reversed.toList()],
    ]) {
      final shape = filled([for (final l in lines) (points: l, closed: true)]);
      expect(winding(shape, const Offset(6, 6)), 1);
      expect(winding(shape, const Offset(12, 12)), 0);
    }
  });
}

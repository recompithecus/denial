import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The flat keyboard's look (ShellKeyboardShape.flat): one tier of fill for
/// the keys that type, one for the keys that act, no outlines, and one
/// outline icon family.
abstract final class OskLook {
  // Colours, type, corners, the veil and the timing come from the shell
  // theme (_SheetStyle); these are the shape's own geometry.

  /// The smallest letter and label a theme can ask for: a password is typed
  /// on these keys.
  static const leastLetter = 16.0;
  static const leastLabel = 10.0;

  /// The tallest line of text the strip has room for, and the strip's paste
  /// chip.
  static const stripLine = 42.0;
  static const chipLine = 28.0;

  /// The strongest veil under a glyph or letter, which keeps its ink.
  static const mostVeil = 0.25;

  static const letterShare = 0.72;
  static const iconSize = 24.0;
  static const iconShare = 0.68;

  /// How far each cap is drawn in from its row's top and bottom, so the
  /// gap drawn between two rows is twice the gap between two keys.
  static double capInset({required double keyGap, required double rowGap}) =>
      math.max(0.0, (2 * keyGap - rowGap) / 2);

  /// A letter's size on a cap of [size], [largest] where it has the room.
  static double letterFor(Size size, double largest) => math.min(
    math.min(largest, size.height * letterShare),
    (size.width - 8) / 0.62,
  );

  /// An icon's size on a cap of [size].
  static double iconFor(Size size) => math.max(
    12.0,
    math.min(math.min(iconSize, size.height * iconShare), size.width - 8),
  );
}

/// The keyboard's outline icons, drawn on a 24-point grid with a 1.75
/// stroke and round ends.
enum OskGlyphShape {
  shift,
  shiftOn,
  capsLock,
  backspace,
  enter,
  language,
  up,
  down,
  left,
  right,
  terminal,
  mic,
  micOff,
  close,
}

class OskGlyph extends StatelessWidget {
  const OskGlyph(
    this.shape, {
    super.key,
    required this.size,
    required this.color,
  });

  final OskGlyphShape shape;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _GlyphPainter(shape, color)),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.shape, this.color);

  final OskGlyphShape shape;
  final Color color;

  static const _stroke = 1.75;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    for (final (path, filled) in oskGlyphPaths(shape)) {
      if (filled) canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.color != color;
}

Path _line(List<(double, double)> points, {bool close = false}) {
  final path = Path()..moveTo(points.first.$1, points.first.$2);
  for (final (x, y) in points.skip(1)) {
    path.lineTo(x, y);
  }
  if (close) path.close();
  return path;
}

/// Shift's arrow, its stem from [top] down to [bottom].
Path _shiftArrow(double top, double shoulder, double bottom) => _line([
  (12, top),
  (4.5, shoulder),
  (8.5, shoulder),
  (8.5, bottom),
  (15.5, bottom),
  (15.5, shoulder),
  (19.5, shoulder),
], close: true);

/// Each part of [shape] on the 24-point grid, and whether it is filled.
/// Only Shift's arrow fills, while Shift is on.
List<(Path, bool)> oskGlyphPaths(OskGlyphShape shape) => switch (shape) {
  OskGlyphShape.shift => [(_shiftArrow(4.5, 12.5, 19), false)],
  OskGlyphShape.shiftOn => [(_shiftArrow(4.5, 12.5, 19), true)],
  OskGlyphShape.capsLock => [
    (_shiftArrow(3.5, 11.5, 16), true),
    (_line([(8.5, 20), (15.5, 20)]), false),
  ],
  OskGlyphShape.backspace => [
    (
      Path()
        ..moveTo(9, 5.5)
        ..lineTo(19, 5.5)
        ..arcToPoint(const Offset(21, 7.5), radius: const Radius.circular(2))
        ..lineTo(21, 16.5)
        ..arcToPoint(const Offset(19, 18.5), radius: const Radius.circular(2))
        ..lineTo(9, 18.5)
        ..lineTo(3, 12)
        ..close(),
      false,
    ),
    (_line([(12.5, 9.5), (17.5, 14.5)]), false),
    (_line([(17.5, 9.5), (12.5, 14.5)]), false),
  ],
  OskGlyphShape.enter => [
    (
      Path()
        ..moveTo(19, 6.5)
        ..lineTo(19, 11.5)
        ..arcToPoint(const Offset(17, 13.5), radius: const Radius.circular(2))
        ..lineTo(5.5, 13.5),
      false,
    ),
    (_line([(9.5, 9.5), (5.5, 13.5), (9.5, 17.5)]), false),
  ],
  OskGlyphShape.language => [
    (
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 8.5)),
      false,
    ),
    (
      Path()..addOval(
        Rect.fromCenter(center: const Offset(12, 12), width: 7.2, height: 17),
      ),
      false,
    ),
    (_line([(3.5, 12), (20.5, 12)]), false),
  ],
  OskGlyphShape.up => [
    (_line([(6.5, 14.5), (12, 9), (17.5, 14.5)]), false),
  ],
  OskGlyphShape.down => [
    (_line([(6.5, 9.5), (12, 15), (17.5, 9.5)]), false),
  ],
  OskGlyphShape.left => [
    (_line([(14.5, 6.5), (9, 12), (14.5, 17.5)]), false),
  ],
  OskGlyphShape.right => [
    (_line([(9.5, 6.5), (15, 12), (9.5, 17.5)]), false),
  ],
  OskGlyphShape.terminal => [
    (
      Path()
        ..addRRect(RRect.fromLTRBR(3, 5, 21, 19, const Radius.circular(2.5))),
      false,
    ),
    (_line([(7, 10), (10, 12.5), (7, 15)]), false),
    (_line([(12.5, 15), (17, 15)]), false),
  ],
  OskGlyphShape.mic => _mic,
  OskGlyphShape.micOff => [..._mic, (_line([(4.5, 4.5), (19.5, 19.5)]), false)],
  OskGlyphShape.close => [
    (_line([(7, 7), (17, 17)]), false),
    (_line([(17, 7), (7, 17)]), false),
  ],
};

/// The microphone: its capsule, the cup under it and its stand.
final List<(Path, bool)> _mic = [
  (
    Path()..addRRect(RRect.fromLTRBR(9, 3.5, 15, 14, const Radius.circular(3))),
    false,
  ),
  (
    Path()
      ..moveTo(5.5, 11.5)
      ..arcToPoint(
        const Offset(18.5, 11.5),
        radius: const Radius.circular(6.5),
        clockwise: false,
      ),
    false,
  ),
  (_line([(12, 18), (12, 20.5)]), false),
];

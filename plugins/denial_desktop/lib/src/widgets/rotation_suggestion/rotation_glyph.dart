import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The rotate glyph, on the icon family's 24-unit grid with a 1.75 stroke
/// and round ends: a phone leaning a quarter of the way, and two arcs whose
/// heads point the way the screen will turn ([sign] 1 clockwise, -1 the
/// other way).
class RotationGlyph extends StatelessWidget {
  const RotationGlyph({
    required this.size,
    required this.color,
    required this.sign,
    super.key,
  });

  final double size;
  final Color color;
  final int sign;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _RotationGlyphPainter(color: color, sign: sign),
  );
}

class _RotationGlyphPainter extends CustomPainter {
  const _RotationGlyphPainter({required this.color, required this.sign});

  final Color color;
  final int sign;

  static const double _grid = 24;
  static const double _stroke = 1.75;
  static const double _arcRadius = 9.4;
  static const double _headLength = 2.7;
  static const double _headHalfWidth = 2.1;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / _grid;
    canvas.save();
    canvas.scale(unit);
    if (sign < 0) {
      canvas.translate(_grid, 0);
      canvas.scale(-1, 1);
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    _phone(canvas, paint);
    _arc(canvas, paint, -78, -22);
    _arc(canvas, paint, 102, 158);
    canvas.restore();
  }

  /// A phone turned 45 degrees anticlockwise about the grid's centre.
  void _phone(Canvas canvas, Paint paint) {
    canvas.save();
    canvas.translate(_grid / 2, _grid / 2);
    canvas.rotate(-math.pi / 4);
    canvas.translate(-_grid / 2, -_grid / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8.6, 5.6, 6.8, 12.8),
        const Radius.circular(1.6),
      ),
      paint,
    );
    canvas.drawLine(const Offset(11, 16), const Offset(13, 16), paint);
    canvas.restore();
  }

  /// A clockwise arc from [from] to [to] degrees with its head at [to].
  void _arc(Canvas canvas, Paint paint, double from, double to) {
    const center = Offset(_grid / 2, _grid / 2);
    final start = from * math.pi / 180;
    final end = to * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: _arcRadius),
      start,
      end - start,
      false,
      paint,
    );
    final tip = center + Offset(math.cos(end), math.sin(end)) * _arcRadius;
    // Along the clockwise tangent at the tip, and across it.
    final along = Offset(-math.sin(end), math.cos(end));
    final across = Offset(along.dy, -along.dx);
    final base = tip - along * _headLength;
    canvas.drawPath(
      Path()
        ..moveTo(
          base.dx + across.dx * _headHalfWidth,
          base.dy + across.dy * _headHalfWidth,
        )
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(
          base.dx - across.dx * _headHalfWidth,
          base.dy - across.dy * _headHalfWidth,
        ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RotationGlyphPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.sign != sign;
}

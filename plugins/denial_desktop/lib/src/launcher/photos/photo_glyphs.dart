import 'package:flutter/widgets.dart';

enum PhotoGlyphShape { text, similar, openWith }

/// A glyph of the shell's outline family, as the drawer's field draws its
/// own: a 24-unit grid with a 1.75-unit round stroke, Lucide's geometry
/// (type, images, external-link).
class PhotoGlyph extends StatelessWidget {
  const PhotoGlyph(
    this.shape, {
    super.key,
    this.size = 24,
    required this.color,
  });

  final PhotoGlyphShape shape;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _PhotoGlyphPainter(shape, color),
      ),
    );
  }
}

/// Lucide's corner: 2 units of the 24-unit grid.
const double _corner = 2;

class _PhotoGlyphPainter extends CustomPainter {
  const _PhotoGlyphPainter(this.shape, this.color);

  final PhotoGlyphShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.shortestSide / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const corner = Radius.circular(_corner);
    switch (shape) {
      case PhotoGlyphShape.text:
        canvas
          ..drawPath(
            Path()
              ..moveTo(4, 7)
              ..lineTo(4, 4)
              ..lineTo(20, 4)
              ..lineTo(20, 7),
            pen,
          )
          ..drawLine(const Offset(9, 20), const Offset(15, 20), pen)
          ..drawLine(const Offset(12, 4), const Offset(12, 20), pen);
      case PhotoGlyphShape.similar:
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(6, 2, 16, 16), corner),
            pen,
          )
          ..drawCircle(const Offset(12, 8), 2, pen)
          ..drawPath(
            Path()
              ..moveTo(22, 13)
              ..lineTo(20.7, 11.7)
              ..arcToPoint(const Offset(17.3, 11.7), radius: corner)
              ..lineTo(11, 18),
            pen,
          )
          ..drawPath(
            Path()
              ..moveTo(18, 22)
              ..lineTo(4, 22)
              ..arcToPoint(const Offset(2, 20), radius: corner)
              ..lineTo(2, 6),
            pen,
          );
      case PhotoGlyphShape.openWith:
        canvas
          ..drawPath(
            Path()
              ..moveTo(15, 3)
              ..lineTo(21, 3)
              ..lineTo(21, 9),
            pen,
          )
          ..drawLine(const Offset(10, 14), const Offset(21, 3), pen)
          ..drawPath(
            Path()
              ..moveTo(18, 13)
              ..lineTo(18, 19)
              ..arcToPoint(const Offset(16, 21), radius: corner)
              ..lineTo(5, 21)
              ..arcToPoint(const Offset(3, 19), radius: corner)
              ..lineTo(3, 8)
              ..arcToPoint(const Offset(5, 6), radius: corner)
              ..lineTo(11, 6),
            pen,
          );
    }
  }

  @override
  bool shouldRepaint(_PhotoGlyphPainter old) =>
      old.shape != shape || old.color != color;
}

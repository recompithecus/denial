part of 'liquid_range_bar.dart';

class _LiquidBarPainter extends CustomPainter {
  _LiquidBarPainter({
    required this.motion,
    required this.colors,
    required this.radius,
    required this.icon,
    required this.iconSize,
    required this.textDirection,
  }) : super(repaint: motion);

  final _LiquidBarMotion motion;
  final _LiquidBarColors colors;
  final double radius;
  final IconData icon;
  final double iconSize;
  final TextDirection textDirection;

  /// Laid-out glyphs by text, size and base ink; fades modulate opacity at
  /// paint time so they do not thrash this cache.
  static final Map<(String, double, int), TextPainter> _glyphs = {};

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(math.min(radius, size.shortestSide / 2)),
    );
    canvas.drawRRect(shape, Paint()..color = colors.track);

    final level = motion.level;
    final fill = liquidFillPath(
      size,
      level: level,
      bulge: motion.surface,
      time: motion.time,
    );
    canvas.save();
    canvas.clipRRect(shape);
    if (level > 0 || motion.surface.abs() > 0.5) {
      canvas.drawPath(fill, Paint()..color = colors.fill);
    }
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.rim,
    );

    // The glyph and, under the finger, the number: in ink over the track
    // and in the fill's ink where the liquid covers them.
    final grabbed = motion.grabbed.clamp(0.0, 1.0);
    final glyph = String.fromCharCode(icon.codePoint);
    final iconCentre = Offset(
      size.width / 2,
      size.height - math.max(22.0, 5 + iconSize / 2),
    );
    final number = '${(level * 100).round()}';
    final numberCentre = Offset(size.width / 2, 22);
    for (final onFill in [false, true]) {
      canvas.save();
      if (onFill) {
        canvas.clipPath(fill);
      } else {
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect)
            ..addPath(fill, Offset.zero),
        );
      }
      final ink = onFill ? colors.inkOnFill : colors.ink;
      final iconPainter = _text(glyph, iconSize, ink, icon: icon);
      iconPainter.paint(
        canvas,
        iconCentre - Offset(iconPainter.width, iconPainter.height) / 2,
      );
      if (grabbed > 0.02) {
        // Quantize fade alpha to keep the glyph cache bounded while avoiding
        // saveLayer-overlap direct-draw fallbacks.
        final alpha = grabbed >= 1
            ? 1.0
            : (grabbed * 16).round().clamp(1, 16) / 16.0;
        final labelColor = alpha >= 1.0
            ? ink
            : ink.withValues(alpha: ink.a * alpha);
        final label = _text(number, 14, labelColor);
        final labelOffset =
            numberCentre - Offset(label.width, label.height) / 2;
        label.paint(canvas, labelOffset);
      }
      canvas.restore();
    }
  }

  TextPainter _text(String text, double size, Color color, {IconData? icon}) {
    final key = (text, size, color.toARGB32());
    final cached = _glyphs[key];
    if (cached != null) return cached;
    if (_glyphs.length >= 96) {
      for (final painter in _glyphs.values) {
        painter.dispose();
      }
      _glyphs.clear();
    }
    return _glyphs[key] = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontFamily: icon?.fontFamily,
          package: icon?.fontPackage,
          fontWeight: icon == null ? FontWeight.w600 : null,
          fontFeatures: icon == null
              ? const [FontFeature.tabularFigures()]
              : null,
          height: icon == null ? null : 1,
        ),
      ),
      textDirection: textDirection,
    )..layout();
  }

  @override
  bool shouldRepaint(_LiquidBarPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.colors != colors ||
      oldDelegate.radius != radius ||
      oldDelegate.icon != icon ||
      oldDelegate.iconSize != iconSize ||
      oldDelegate.textDirection != textDirection;
}

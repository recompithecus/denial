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
    final level = motion.level;
    final bulge = motion.surface;
    final calm = bulge.abs() < 1e-3;
    final fillY = size.height * (1 - level);
    Path? fillPath;

    if (calm && level >= 1) {
      canvas.drawRRect(shape, Paint()..color = colors.fill);
    } else {
      canvas.drawRRect(shape, Paint()..color = colors.track);
      if (calm) {
        if (level > 0) {
          canvas.save();
          canvas.clipRRect(shape);
          canvas.drawRect(
            Rect.fromLTRB(0, fillY, size.width, size.height),
            Paint()..color = colors.fill,
          );
          canvas.restore();
        }
      } else if (level > 0 || bulge.abs() > 0.5) {
        fillPath = liquidFillPath(
          size,
          level: level,
          bulge: bulge,
          time: motion.time,
        );
        canvas.save();
        canvas.clipRRect(shape);
        canvas.drawPath(fillPath, Paint()..color = colors.fill);
        canvas.restore();
      }
    }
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

    // Convex hull bound of the liquid surface curve: outside [waveMinY, waveMaxY]
    // a glyph lies wholly in dry ink or wholly in fill ink and needs no clip.
    final wavePad = calm ? 0.0 : bulge.abs() + 1.0;
    final waveMinY = fillY - wavePad;
    final waveMaxY = fillY + wavePad;

    Path? dryPath;
    void paintSplit(
      TextPainter dryPainter,
      TextPainter wetPainter,
      Offset topLeft,
      double height,
    ) {
      final top = topLeft.dy;
      final bottom = top + height;
      if (bottom <= waveMinY) {
        dryPainter.paint(canvas, topLeft);
        return;
      }
      if (top >= waveMaxY) {
        wetPainter.paint(canvas, topLeft);
        return;
      }
      if (calm) {
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(0, 0, size.width, fillY));
        dryPainter.paint(canvas, topLeft);
        canvas.restore();
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(0, fillY, size.width, size.height));
        wetPainter.paint(canvas, topLeft);
        canvas.restore();
        return;
      }
      final fill = fillPath ??= liquidFillPath(
        size,
        level: level,
        bulge: bulge,
        time: motion.time,
      );
      dryPath ??= Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect)
        ..addPath(fill, Offset.zero);
      canvas.save();
      canvas.clipPath(dryPath!);
      dryPainter.paint(canvas, topLeft);
      canvas.restore();
      canvas.save();
      canvas.clipPath(fill);
      wetPainter.paint(canvas, topLeft);
      canvas.restore();
    }

    final iconDry = _text(glyph, iconSize, colors.ink, icon: icon);
    final iconWet = _text(glyph, iconSize, colors.inkOnFill, icon: icon);
    paintSplit(
      iconDry,
      iconWet,
      iconCentre - Offset(iconDry.width, iconDry.height) / 2,
      iconDry.height,
    );

    if (grabbed > 0.02) {
      // Quantize fade alpha to keep the glyph cache bounded while avoiding
      // saveLayer-overlap direct-draw fallbacks.
      final alpha = grabbed >= 1
          ? 1.0
          : (grabbed * 16).round().clamp(1, 16) / 16.0;
      Color fade(Color ink) =>
          alpha >= 1.0 ? ink : ink.withValues(alpha: ink.a * alpha);
      final labelDry = _text(number, 14, fade(colors.ink));
      final labelWet = _text(number, 14, fade(colors.inkOnFill));
      paintSplit(
        labelDry,
        labelWet,
        numberCentre - Offset(labelDry.width, labelDry.height) / 2,
        labelDry.height,
      );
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

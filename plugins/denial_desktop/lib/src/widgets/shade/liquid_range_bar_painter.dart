part of 'liquid_range_bar.dart';

class _LiquidBarPainter extends CustomPainter {
  _LiquidBarPainter({
    required this.motion,
    required this.colors,
    required this.radius,
    required this.icon,
    required this.icons,
    required this.iconSize,
    required this.textDirection,
    this.belowIcon,
    this.readout,
  }) : super(repaint: motion);

  final _LiquidBarMotion motion;
  final _LiquidBarColors colors;
  final double radius;
  final IconData icon;

  /// The theme's icons, for [icon] and [belowIcon]; null without any.
  final ShellIconFamily? icons;
  final double iconSize;
  final TextDirection textDirection;

  /// The icon below the bar's stop, in place of [icon].
  final IconData? belowIcon;
  final String Function(double value)? readout;

  /// Laid-out glyphs by text, font, size, base ink and weight; fades modulate
  /// opacity at paint time so they do not thrash this cache.
  static final Map<(String, String?, double, int, FontWeight?), TextPainter>
  _glyphs = {};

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

    // The glyph, the stop's notches and, under the finger, the number: in
    // ink over the track and in the fill's ink where the liquid covers them.
    final grabbed = motion.grabbed.clamp(0.0, 1.0);
    final iconCentre = Offset(
      size.width / 2,
      size.height - math.max(22.0, 5 + iconSize / 2),
    );
    final number = readout?.call(level) ?? '${(level * 100).round()}';
    final numberCentre = Offset(size.width / 2, 22);
    final below = belowIcon == null ? 0.0 : motion.below;
    final stop = motion.detent;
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
      // Below the stop the icon turns: the sun shrinks away as the moon,
      // drawn a little smaller to match its weight, grows in.
      _glyph(canvas, icon, iconSize, ink, iconCentre, 1 - below, 1 - below / 4);
      if (belowIcon case final moon? when below > 0) {
        _glyph(
          canvas,
          moon,
          iconSize * 0.95,
          ink,
          iconCentre,
          below,
          0.75 + below / 4,
        );
      }
      if (stop != null) {
        _notches(canvas, shape, size.height * (1 - stop), ink, onFill);
      }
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

  void _glyph(
    Canvas canvas,
    IconData icon,
    double size,
    Color ink,
    Offset centre,
    double opacity,
    double scale,
  ) {
    if (opacity <= 0.01) return;
    final painters = switch (icons?.of(icon)) {
      null => [
        _text(String.fromCharCode(icon.codePoint), size, ink, icon: icon),
      ],
      final themed => [
        for (final (index, part) in themed.parts.indexed)
          _laid(part.character, themed.style(index, size, ink)),
      ],
    };
    void paint() {
      for (final painter in painters) {
        painter.paint(
          canvas,
          centre - Offset(painter.width, painter.height) / 2,
        );
      }
    }

    if (opacity >= 1 && scale == 1) {
      paint();
      return;
    }
    final extent = painters.first.size;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(scale);
    canvas.translate(-centre.dx, -centre.dy);
    canvas.saveLayer(
      Rect.fromCenter(
        center: centre,
        width: extent.width,
        height: extent.height,
      ).inflate(2),
      Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
    );
    paint();
    canvas.restore();
    canvas.restore();
  }

  /// Short marks on both edges at the stop, [y] from the top. They lengthen
  /// and brighten as the finger pulls on the stop.
  void _notches(Canvas canvas, RRect shape, double y, Color ink, bool onFill) {
    final tension = motion.tension;
    final alpha = (0.42 + 0.58 * tension) * (onFill ? 0.75 : 1);
    final length = 6 + 3 * tension;
    final paint = Paint()
      ..color = ink.withValues(alpha: ink.a * alpha)
      ..strokeWidth = 1.5 + tension
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawLine(Offset(0, y), Offset(length, y), paint);
    canvas.drawLine(
      Offset(shape.width - length, y),
      Offset(shape.width, y),
      paint,
    );
    canvas.restore();
  }

  TextPainter _text(String text, double size, Color color, {IconData? icon}) =>
      _laid(
        text,
        TextStyle(
          fontSize: size,
          color: color,
          fontFamily: icon == null ? colors.family : icon.fontFamily,
          package: icon?.fontPackage,
          fontWeight: icon == null ? colors.weight : null,
          fontFeatures: icon == null
              ? const [FontFeature.tabularFigures()]
              : null,
          height: icon == null ? null : 1,
        ),
      );

  TextPainter _laid(String text, TextStyle style) {
    final key = (
      text,
      style.fontFamily,
      style.fontSize!,
      style.color!.toARGB32(),
      style.fontWeight,
    );
    final cached = _glyphs[key];
    if (cached != null) return cached;
    if (_glyphs.length >= 96) {
      for (final painter in _glyphs.values) {
        painter.dispose();
      }
      _glyphs.clear();
    }
    return _glyphs[key] = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
    )..layout();
  }

  @override
  bool shouldRepaint(_LiquidBarPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.colors != colors ||
      oldDelegate.radius != radius ||
      oldDelegate.icon != icon ||
      oldDelegate.icons != icons ||
      oldDelegate.belowIcon != belowIcon ||
      oldDelegate.readout != readout ||
      oldDelegate.iconSize != iconSize ||
      oldDelegate.textDirection != textDirection;
}

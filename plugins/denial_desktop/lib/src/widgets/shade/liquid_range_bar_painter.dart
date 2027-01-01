part of 'liquid_range_bar.dart';

class _LiquidBarPainter extends CustomPainter {
  _LiquidBarPainter({
    required this.motion,
    required this.colors,
    required this.radius,
    required this.icon,
    required this.iconSize,
    required this.iconInset,
    required this.textDirection,
    this.belowIcon,
    this.steps,
    this.readout,
  }) : super(repaint: motion);

  final _LiquidBarMotion motion;
  final _LiquidBarColors colors;
  final double radius;
  final IconData icon;
  final double iconSize;
  final double iconInset;
  final TextDirection textDirection;

  /// The icon below the bar's stop, in place of [icon].
  final IconData? belowIcon;
  final LiquidBarSteps? steps;
  final String Function(double value)? readout;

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
    Path? fillPath = _paintTrack(
      canvas,
      shape,
      size,
      level,
      bulge,
      calm,
      fillY,
    );

    // The glyph, the stop's notches and, under the finger, the number: in
    // ink over the track and in the fill's ink where the liquid covers them.
    final grabbed = motion.grabbed.clamp(0.0, 1.0);
    final iconCentre = Offset(size.width / 2, size.height - iconInset);
    final number = readout?.call(level) ?? '${(level * 100).round()}';
    final numberCentre = Offset(size.width / 2, 22);

    // Convex hull bound of the liquid surface curve: outside [waveMinY, waveMaxY]
    // a glyph lies wholly in dry ink or wholly in fill ink and needs no clip.
    final wavePad = calm ? 0.0 : bulge.abs() + 1.0;
    final waveMinY = fillY - wavePad;
    final waveMaxY = fillY + wavePad;

    Path? dryPath;
    // Draws what lies between [top] and [bottom] in each ink where it shows.
    void paintSplit(
      double top,
      double bottom,
      void Function(Color ink, {required bool onFill}) draw,
    ) {
      if (bottom <= waveMinY) {
        draw(colors.ink, onFill: false);
        return;
      }
      if (top >= waveMaxY) {
        draw(colors.inkOnFill, onFill: true);
        return;
      }
      if (calm) {
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(0, 0, size.width, fillY));
        draw(colors.ink, onFill: false);
        canvas.restore();
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(0, fillY, size.width, size.height));
        draw(colors.inkOnFill, onFill: true);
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
      draw(colors.ink, onFill: false);
      canvas.restore();
      canvas.save();
      canvas.clipPath(fill);
      draw(colors.inkOnFill, onFill: true);
      canvas.restore();
    }

    final below = belowIcon == null ? 0.0 : motion.below;
    final iconHeight = _text(
      String.fromCharCode(icon.codePoint),
      iconSize,
      colors.ink,
      icon: icon,
    ).height;
    paintSplit(iconCentre.dy - iconHeight / 2, iconCentre.dy + iconHeight / 2, (
      ink, {
      required onFill,
    }) {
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
    });

    if (motion.detent case final stop?) {
      final y = size.height * (1 - stop);
      // Half of the widest mark ([_notches]).
      paintSplit(
        y - 1.25,
        y + 1.25,
        (ink, {required onFill}) => _notches(canvas, shape, y, ink, onFill),
      );
    }

    if (steps case final stops?) {
      _ticks(canvas, shape, stops, paintSplit);
    }

    if (grabbed > 0.02) {
      // Quantize fade alpha to keep the glyph cache bounded while avoiding
      // saveLayer-overlap direct-draw fallbacks.
      final alpha = grabbed >= 1
          ? 1.0
          : (grabbed * 16).round().clamp(1, 16) / 16.0;
      TextPainter label(Color ink) => _text(
        number,
        steps == null ? 14 : 18,
        alpha >= 1.0 ? ink : ink.withValues(alpha: ink.a * alpha),
      );
      final height = label(colors.ink).height;
      paintSplit(numberCentre.dy - height / 2, numberCentre.dy + height / 2, (
        ink, {
        required onFill,
      }) {
        final painter = label(ink);
        painter.paint(
          canvas,
          numberCentre - Offset(painter.width, painter.height) / 2,
        );
      });
    }
  }

  Path? _paintTrack(
    Canvas canvas,
    RRect shape,
    Size size,
    double level,
    double bulge,
    bool calm,
    double fillY,
  ) {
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
    return fillPath;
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
    final painter = _text(
      String.fromCharCode(icon.codePoint),
      size,
      ink,
      icon: icon,
    );
    final offset = centre - Offset(painter.width, painter.height) / 2;
    if (opacity >= 1 && scale == 1) {
      painter.paint(canvas, offset);
      return;
    }
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(scale);
    canvas.translate(-centre.dx, -centre.dy);
    canvas.saveLayer(
      (offset & painter.size).inflate(2),
      Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
    );
    painter.paint(canvas, offset);
    canvas.restore();
    canvas.restore();
  }

  void _ticks(
    Canvas canvas,
    RRect shape,
    LiquidBarSteps stops,
    void Function(double, double, void Function(Color, {required bool onFill}))
    split,
  ) {
    canvas.save();
    canvas.clipRRect(shape);
    final selected = motion.target == 0 ? null : stops.index(motion.target);
    for (var i = 0; i < stops.count; i++) {
      final end = i == stops.count - 1;
      final y = end ? 4.0 : shape.height * (1 - stops.fill(i));
      final hit = selected == i;
      final length = hit ? 14.0 : (end ? 10.0 : 6.0);
      split(y - 1, y + 1, (ink, {required onFill}) {
        final paint = Paint()
          ..color = hit ? ink : ink.withValues(alpha: ink.a * 0.35)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        final left = end ? (shape.width - length) / 2 : 0.0;
        canvas.drawLine(Offset(left, y), Offset(left + length, y), paint);
        if (!end) {
          canvas.drawLine(
            Offset(shape.width - length, y),
            Offset(shape.width, y),
            paint,
          );
        }
      });
    }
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
      oldDelegate.belowIcon != belowIcon ||
      oldDelegate.steps != steps ||
      oldDelegate.readout != readout ||
      oldDelegate.iconSize != iconSize ||
      oldDelegate.iconInset != iconInset ||
      oldDelegate.textDirection != textDirection;
}

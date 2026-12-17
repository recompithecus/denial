part of 'shell_osk_panel.dart';

/// The sheet's refined look: one tier of fill for the keys that type, one
/// for the keys that act, no outlines, and one outline icon family.
abstract final class _RefinedLook {
  static const radius = 6.0;
  static const letterSize = 26.0;
  static const letterShare = 0.72;
  static const letterWeight = FontWeight.w500;
  static const functionLabelSize = 16.0;
  static const shortcutLabelSize = 14.0;
  static const labelWeight = FontWeight.w500;
  static const spaceLabelSize = 15.0;
  static const iconSize = 24.0;
  static const iconShare = 0.68;
}

/// The keyboard's outline icons, drawn on a 24-point grid with a 1.75
/// stroke and round ends.
enum _GlyphShape {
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
  check,
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.shape, {required this.size, required this.color});

  final _GlyphShape shape;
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

  final _GlyphShape shape;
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
    for (final (path, filled) in _paths(shape)) {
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

/// Each part of [shape], and whether it is filled.
List<(Path, bool)> _paths(_GlyphShape shape) => switch (shape) {
  _GlyphShape.shift => [(_shiftArrow(4.5, 12.5, 19), false)],
  _GlyphShape.shiftOn => [(_shiftArrow(4.5, 12.5, 19), true)],
  _GlyphShape.capsLock => [
    (_shiftArrow(3.5, 11.5, 16), true),
    (_line([(8.5, 20), (15.5, 20)]), false),
  ],
  _GlyphShape.backspace => [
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
  _GlyphShape.enter => [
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
  _GlyphShape.language => [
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
  _GlyphShape.up => [
    (_line([(6.5, 14.5), (12, 9), (17.5, 14.5)]), false),
  ],
  _GlyphShape.down => [
    (_line([(6.5, 9.5), (12, 15), (17.5, 9.5)]), false),
  ],
  _GlyphShape.left => [
    (_line([(14.5, 6.5), (9, 12), (14.5, 17.5)]), false),
  ],
  _GlyphShape.right => [
    (_line([(9.5, 6.5), (15, 12), (9.5, 17.5)]), false),
  ],
  _GlyphShape.terminal => [
    (
      Path()
        ..addRRect(RRect.fromLTRBR(3, 5, 21, 19, const Radius.circular(2.5))),
      false,
    ),
    (_line([(7, 10), (10, 12.5), (7, 15)]), false),
    (_line([(12.5, 15), (17, 15)]), false),
  ],
  _GlyphShape.check => [
    (_line([(5, 12.5), (9.5, 17), (19, 7.5)]), false),
  ],
};

/// The cluster switch's face: one dot per preset, [active]'s filled.
class _SwitchDots extends StatelessWidget {
  const _SwitchDots({
    required this.active,
    required this.count,
    required this.box,
    required this.color,
  });

  final int active;
  final int count;
  final Size box;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dot = math.max(
      4.0,
      math.min(
        7.0,
        math.min(box.height * 0.16, (box.width - 12) / (count * 2)),
      ),
    );
    final gap = dot * 0.9;
    return SizedBox(
      width: count * dot + (count - 1) * gap,
      height: dot,
      child: CustomPaint(painter: _DotsPainter(active, count, dot, gap, color)),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.active, this.count, this.dot, this.gap, this.color);

  final int active;
  final int count;
  final double dot;
  final double gap;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (var index = 0; index < count; index++) {
      final centre = Offset(dot / 2 + index * (dot + gap), dot / 2);
      if (index == active) {
        canvas.drawCircle(centre, dot / 2, Paint()..color = color);
      } else {
        canvas.drawCircle(
          centre,
          dot / 2 - 0.75,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) =>
      oldDelegate.active != active ||
      oldDelegate.count != count ||
      oldDelegate.dot != dot ||
      oldDelegate.color != color;
}

/// A cluster key new to its cell after the preset switch: it fades in and
/// slides 8 points from [direction]'s side, in 150 ms.
class _ClusterKeyEntrance extends StatefulWidget {
  const _ClusterKeyEntrance({required this.direction, required this.child});

  final int direction;
  final Widget child;

  @override
  State<_ClusterKeyEntrance> createState() => _ClusterKeyEntranceState();
}

class _ClusterKeyEntranceState extends State<_ClusterKeyEntrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    value: 1,
  );
  late final _shift = widget.direction;
  bool _started = false;

  static const _curve = Cubic(0, 0, 0.2, 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_shift != 0 && !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) {
      final t = _curve.transform(_controller.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(8 * _shift * (1 - t), 0),
          child: child,
        ),
      );
    },
    child: widget.child,
  );
}

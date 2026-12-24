import 'package:flutter/widgets.dart';

/// Denial's own line icons, for the keyboard and for the controls that
/// [ShellBuiltInIcon] draws: on a 24-point grid with a 1.75 stroke and round
/// ends. They are code, and no theme supplies one.
enum ShellLineGlyph {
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
  close,
  forward,
  back,
  search,
  send,
  next,
  paste,
  unlock,
  spaceBar,
  lock,
  sim,
  shield,
  power,
  restart,
  refresh,
  logout,
  sleep,
  hibernate,
}

class ShellLineIcon extends StatelessWidget {
  const ShellLineIcon(
    this.shape, {
    super.key,
    required this.size,
    required this.color,
  });

  final ShellLineGlyph shape;
  final double size;
  final Color color;

  // As [Icon] is: a parent that sets another size gives it room, and leaves
  // the drawing as large as it was asked for.
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Center(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _LineGlyphPainter(shape, color)),
      ),
    ),
  );
}

class _LineGlyphPainter extends CustomPainter {
  const _LineGlyphPainter(this.shape, this.color);

  final ShellLineGlyph shape;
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
    for (final (path, filled) in shellLineGlyphPaths(shape)) {
      if (filled) canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_LineGlyphPainter oldDelegate) =>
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

/// Part of the circle the turning icons share, clockwise from [start], in
/// radians, for [sweep].
Path _turn(double start, double sweep) => Path()
  ..addArc(
    Rect.fromCircle(center: const Offset(12, 12.5), radius: 7.5),
    start,
    sweep,
  );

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
List<(Path, bool)> shellLineGlyphPaths(ShellLineGlyph shape) => switch (shape) {
  ShellLineGlyph.shift => [(_shiftArrow(4.5, 12.5, 19), false)],
  ShellLineGlyph.shiftOn => [(_shiftArrow(4.5, 12.5, 19), true)],
  ShellLineGlyph.capsLock => [
    (_shiftArrow(3.5, 11.5, 16), true),
    (_line([(8.5, 20), (15.5, 20)]), false),
  ],
  ShellLineGlyph.backspace => [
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
  ShellLineGlyph.enter => [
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
  ShellLineGlyph.language => [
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
  ShellLineGlyph.up => [
    (_line([(6.5, 14.5), (12, 9), (17.5, 14.5)]), false),
  ],
  ShellLineGlyph.down => [
    (_line([(6.5, 9.5), (12, 15), (17.5, 9.5)]), false),
  ],
  ShellLineGlyph.left => [
    (_line([(14.5, 6.5), (9, 12), (14.5, 17.5)]), false),
  ],
  ShellLineGlyph.right => [
    (_line([(9.5, 6.5), (15, 12), (9.5, 17.5)]), false),
  ],
  ShellLineGlyph.check => [
    (_line([(5, 12.5), (10, 17.5), (19, 7)]), false),
  ],
  ShellLineGlyph.close => [
    (_line([(6.5, 6.5), (17.5, 17.5)]), false),
    (_line([(17.5, 6.5), (6.5, 17.5)]), false),
  ],
  ShellLineGlyph.forward => [
    (_line([(5, 12), (19, 12)]), false),
    (_line([(13, 6), (19, 12), (13, 18)]), false),
  ],
  ShellLineGlyph.back => [
    (_line([(19, 12), (5, 12)]), false),
    (_line([(11, 6), (5, 12), (11, 18)]), false),
  ],
  ShellLineGlyph.search => [
    (
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 6.5)),
      false,
    ),
    (_line([(15.75, 15.75), (20, 20)]), false),
  ],
  ShellLineGlyph.send => [
    (_line([(4, 5), (20.5, 12), (4, 19), (6.5, 12)], close: true), false),
    (_line([(6.5, 12), (12.5, 12)]), false),
  ],
  ShellLineGlyph.next => [
    (_line([(3.5, 12), (15.5, 12)]), false),
    (_line([(10, 6.5), (15.5, 12), (10, 17.5)]), false),
    (_line([(20, 6.5), (20, 17.5)]), false),
  ],
  ShellLineGlyph.paste => [
    (
      Path()
        ..moveTo(8.5, 5)
        ..lineTo(7, 5)
        ..arcToPoint(
          const Offset(5, 7),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(5, 18.5)
        ..arcToPoint(
          const Offset(7, 20.5),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(17, 20.5)
        ..arcToPoint(
          const Offset(19, 18.5),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(19, 7)
        ..arcToPoint(
          const Offset(17, 5),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(15.5, 5),
      false,
    ),
    (
      Path()..addRRect(
        RRect.fromLTRBR(8.5, 3.5, 15.5, 7.5, const Radius.circular(1.25)),
      ),
      false,
    ),
  ],
  ShellLineGlyph.lock => [
    (
      Path()
        ..addRRect(RRect.fromLTRBR(5, 11, 19, 20.5, const Radius.circular(2))),
      false,
    ),
    (
      Path()
        ..moveTo(8, 11)
        ..lineTo(8, 7.5)
        ..arcToPoint(const Offset(16, 7.5), radius: const Radius.circular(4))
        ..lineTo(16, 11),
      false,
    ),
  ],
  ShellLineGlyph.sim => [
    (
      _line([
        (6, 9), (11, 3.5), (18, 3.5), (18, 20.5), (6, 20.5), //
      ], close: true),
      false,
    ),
    (Path()..addRect(const Rect.fromLTRB(9, 12, 15, 17)), false),
  ],
  ShellLineGlyph.shield => [
    (
      Path()
        ..moveTo(12, 3.5)
        ..lineTo(19, 6)
        ..lineTo(19, 11.5)
        ..quadraticBezierTo(19, 17.5, 12, 20.5)
        ..quadraticBezierTo(5, 17.5, 5, 11.5)
        ..lineTo(5, 6)
        ..close(),
      false,
    ),
  ],
  ShellLineGlyph.power => [
    (_line([(12, 3.5), (12, 11.5)]), false),
    (_turn(-0.95, 5.05), false),
  ],
  ShellLineGlyph.restart => [
    (_turn(-1.0, 5.1), false),
    (_line([(12.6, 2), (16, 5.6), (11.6, 7.8)]), false),
  ],
  ShellLineGlyph.refresh => [
    (_turn(0.35, 5.2), false),
    (_line([(19.5, 4), (19.5, 9), (14.5, 9)]), false),
  ],
  ShellLineGlyph.logout => [
    (_line([(10, 4), (4.5, 4), (4.5, 20), (10, 20)]), false),
    (_line([(9.5, 12), (20, 12)]), false),
    (_line([(15.5, 7.5), (20, 12), (15.5, 16.5)]), false),
  ],
  ShellLineGlyph.sleep => [
    (
      Path()
        ..moveTo(19.5, 14.5)
        ..arcToPoint(
          const Offset(9.5, 4.5),
          radius: const Radius.circular(8),
          largeArc: true,
        )
        ..arcToPoint(
          const Offset(19.5, 14.5),
          radius: const Radius.circular(8),
          clockwise: false,
        )
        ..close(),
      false,
    ),
  ],
  ShellLineGlyph.hibernate => [
    (_line([(12, 3.5), (12, 20.5)]), false),
    (_line([(4.6, 7.75), (19.4, 16.25)]), false),
    (_line([(4.6, 16.25), (19.4, 7.75)]), false),
  ],
  ShellLineGlyph.unlock => [
    (
      Path()
        ..addRRect(RRect.fromLTRBR(5, 11, 19, 20.5, const Radius.circular(2))),
      false,
    ),
    (
      Path()
        ..moveTo(8, 11)
        ..lineTo(8, 7.5)
        ..arcToPoint(const Offset(15.8, 6.4), radius: const Radius.circular(4)),
      false,
    ),
  ],
  ShellLineGlyph.spaceBar => [
    (_line([(5, 11), (5, 15), (19, 15), (19, 11)]), false),
  ],
  ShellLineGlyph.terminal => [
    (
      Path()
        ..addRRect(RRect.fromLTRBR(3, 5, 21, 19, const Radius.circular(2.5))),
      false,
    ),
    (_line([(7, 10), (10, 12.5), (7, 15)]), false),
    (_line([(12.5, 15), (17, 15)]), false),
  ],
};

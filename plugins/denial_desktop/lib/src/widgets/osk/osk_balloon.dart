import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/tokens.dart';

import 'package:denial_desktop/src/widgets/osk/osk_glyphs.dart';

/// Where the sheet's balloon stands: [key] as it is drawn, and [head]
/// above it with the characters, [glyph] tall.
class OskBalloonShape {
  const OskBalloonShape({
    required this.key,
    required this.head,
    required this.glyph,
  });

  final Rect key;
  final Rect head;
  final double glyph;

  /// The balloon's whole extent, head and key.
  Rect get bounds => Rect.fromLTRB(
    math.min(head.left, key.left),
    head.top,
    math.max(head.right, key.right),
    key.bottom,
  );
}

/// The balloon over [key], in a panel [panelWidth] wide, whose letters are
/// [letterSize] where a key has the room. A key's own
/// character gets a head a little wider than the key; [choices] gives
/// the cells of the accents a long press offered, where the panel picks
/// them.
OskBalloonShape oskBalloonShape(
  Rect key, {
  required double panelWidth,
  required double letterSize,
  ({double left, double width})? choices,
}) {
  final glyph = (OskLook.letterFor(key.size, letterSize) * 1.55).clamp(
    26.0,
    42.0,
  );
  final headHeight = glyph * 1.3;
  final top = key.top - 4 - headHeight;
  if (choices != null) {
    return OskBalloonShape(
      key: key,
      head: Rect.fromLTWH(choices.left, top, choices.width, headHeight),
      glyph: glyph,
    );
  }
  final width = math.max(key.width + 2 * _spread(key), glyph * 1.25);
  final left = (key.center.dx - width / 2)
      .clamp(0.0, math.max(0.0, panelWidth - width))
      .toDouble();
  return OskBalloonShape(
    key: key,
    head: Rect.fromLTWH(left, top, width, headHeight),
    glyph: glyph,
  );
}

/// How far the neck reaches past each side of [key].
double _spread(Rect key) => (key.width * 0.25).clamp(6.0, 12.0).toDouble();

/// The balloon's outline around [key] and [head]: their corners [rk] and
/// [rh] round, and a neck that leaves the head near the key.
Path oskBalloonPath(Rect key, Rect head, double rk, double rh) {
  final neck = math.min(key.height * 0.4, 16.0);
  final spread = _spread(key);
  final hb = head.bottom;
  final nl = math.max(head.left, key.left - spread);
  final nr = math.min(head.right, key.right + spread);
  final rightFlush = nr >= head.right - 0.5;
  final leftFlush = nl <= head.left + 0.5;
  final right = rightFlush ? Offset(head.right, hb - rh * 0.5) : Offset(nr, hb);
  final left = leftFlush ? Offset(head.left, hb - rh * 0.5) : Offset(nl, hb);
  final path = Path()
    ..moveTo(head.left + rh, head.top)
    ..lineTo(head.right - rh, head.top)
    ..quadraticBezierTo(head.right, head.top, head.right, head.top + rh);
  if (rightFlush) {
    path.lineTo(head.right, hb - rh * 0.5);
  } else {
    path
      ..lineTo(head.right, hb - rh)
      ..quadraticBezierTo(head.right, hb, head.right - rh, hb)
      ..lineTo(nr, hb);
  }
  path
    ..cubicTo(
      right.dx,
      right.dy + neck * 0.5,
      key.right,
      key.top + neck * 0.15,
      key.right,
      key.top + neck,
    )
    ..lineTo(key.right, key.bottom - rk)
    ..quadraticBezierTo(key.right, key.bottom, key.right - rk, key.bottom)
    ..lineTo(key.left + rk, key.bottom)
    ..quadraticBezierTo(key.left, key.bottom, key.left, key.bottom - rk)
    ..lineTo(key.left, key.top + neck)
    ..cubicTo(
      key.left,
      key.top + neck * 0.15,
      left.dx,
      left.dy + neck * 0.5,
      left.dx,
      left.dy,
    );
  if (!leftFlush) {
    path
      ..lineTo(head.left + rh, hb)
      ..quadraticBezierTo(head.left, hb, head.left, hb - rh);
  }
  path
    ..lineTo(head.left, head.top + rh)
    ..quadraticBezierTo(head.left, head.top, head.left + rh, head.top)
    ..close();
  return path;
}

/// Paints the balloon of [shape], moved by [origin], in [color] over a
/// soft shadow. Its foot has the key's corners, [radius], and its head
/// rounder ones, as far as their sizes allow.
class OskBalloonPainter extends CustomPainter {
  const OskBalloonPainter({
    required this.shape,
    required this.origin,
    required this.color,
    required this.radius,
  });

  final OskBalloonShape shape;
  final Offset origin;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final key = shape.key.shift(-origin);
    final head = shape.head.shift(-origin);
    final path = oskBalloonPath(
      key,
      head,
      math.min(radius, math.min(key.height / 4, key.width / 2)),
      math.min(radius * 1.7, head.height / 3),
    );
    canvas.drawPath(
      path.shift(const Offset(0, 2)),
      Paint()
        ..color = ShellMediaColors.shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(OskBalloonPainter oldDelegate) =>
      oldDelegate.shape.key != shape.key ||
      oldDelegate.shape.head != shape.head ||
      oldDelegate.origin != origin ||
      oldDelegate.color != color ||
      oldDelegate.radius != radius;
}

/// Shows the balloon from [top] down while it rises; the shadow spills
/// past the sides.
class OskRiseClipper extends CustomClipper<Rect> {
  const OskRiseClipper({required this.top});

  final double top;

  static const _spill = 16.0;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -_spill,
    top <= 0 ? -_spill : top,
    size.width + _spill,
    size.height + _spill,
  );

  @override
  bool shouldReclip(OskRiseClipper oldClipper) => oldClipper.top != top;
}

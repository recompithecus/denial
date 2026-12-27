part of 'status_glyphs.dart';

/// The marks in lines, for a theme that brings its own icons: they stand
/// beside those, and Denial's solid ones would not match. The same boxes and
/// the same states; only the drawing differs. Filled paths and rounded
/// rectangles alone, as Denial's marks are, and for their reason.
class _LineMarks {
  const _LineMarks._(this.width, this.dimAlpha);

  /// The theme's, or null for Denial's own.
  static _LineMarks? of(BuildContext context) {
    final stroke = ShellIconScope.of(context)?.stroke;
    if (stroke == null) return null;
    final coarse = (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1) < 1.5;
    return _LineMarks._(stroke * _grid / _ink, coarse ? 0.32 : 0.42);
  }

  /// A line's width on the marks' grid: `icons.stroke`, at the size an icon
  /// has when its ink is as tall as the marks.
  final double width;

  /// How much of an icon's 24 units its ink would take to be as tall as the
  /// marks. Icons of this shape take 18: at that the marks are lost over a
  /// picture, so they are a little heavier than the icons beside them.
  static const double _ink = 15;

  /// Unlit parts. On a phone a thin one at Denial's 0.3 cannot be seen. On a
  /// 1x desk a thin lit part falls between two pixels and pales, so the unlit
  /// ones have to be further from it.
  final double dimAlpha;

  /// Thinner, a lit part no longer stands out from an unlit one.
  double get _line => math.max(width, 1);

  void signal(Canvas canvas, Paint Function(int bar) tone) {
    final line = _line;
    for (var i = 0; i < 4; i++) {
      final left = i * (_signalWidth - line) / 3;
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          _grid - math.max(_grid * _barHeights[i], line),
          left + line,
          _grid,
          Radius.circular(line / 2),
        ),
        tone(i),
      );
    }
  }

  /// A dot and two arcs, where Denial has a wedge and two.
  void wifi(Canvas canvas, Paint Function(int segment) tone) {
    final line = _line;
    final dot = line * 0.7;
    final origin = Offset(_wifiHalfWidth, _grid - dot);
    final outer = origin.dy - line / 2;
    canvas.drawCircle(origin, dot, tone(0));
    for (final (segment, radius) in [(1, outer * 0.52), (2, outer)]) {
      canvas.drawPath(
        _roundedArcPath(
          origin,
          radius,
          -math.pi / 2 - _wifiHalfAngle,
          2 * _wifiHalfAngle,
          line,
        ),
        tone(segment),
      );
    }
  }

  /// The case and its nub. The charge goes in [batteryInner].
  void battery(Canvas canvas, Color color) {
    final line = _line;
    canvas
      ..drawRRect(
        RRect.fromLTRBR(
          line / 2,
          line / 2,
          _batteryBody - line / 2,
          _grid - line / 2,
          const Radius.circular(_batteryCorner),
        ),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = line,
      )
      ..drawRRect(
        RRect.fromLTRBR(
          _batteryWidth - line,
          (_grid - _batteryNubHeight) / 2,
          _batteryWidth,
          (_grid + _batteryNubHeight) / 2,
          Radius.circular(line / 2),
        ),
        Paint()..color = color,
      );
  }

  static const double _batteryCorner = 3.4;
  static const _chargeCorner = 1.2;

  /// The gap between the case and a full charge.
  static const double _batteryGap = 1.3;

  RRect get batteryInner {
    final inset = _line + _batteryGap;
    return RRect.fromLTRBR(
      inset,
      inset,
      _batteryBody - inset,
      _grid - inset,
      const Radius.circular(_chargeCorner),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _LineMarks && other.width == width && other.dimAlpha == dimAlpha;

  @override
  int get hashCode => Object.hash(width, dimAlpha);
}

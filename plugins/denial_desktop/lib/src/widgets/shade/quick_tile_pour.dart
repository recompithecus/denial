part of 'quick_settings_tiles.dart';

/// The accent liquid in a tile: its level rises to full when the tile
/// turns on and falls to empty when it turns off, its surface bulging
/// where the tap landed and ringing as it settles.
class _TilePour extends ChangeNotifier {
  _TilePour(TickerProvider vsync, bool active)
    : _level = LiquidSpring(active ? 1 : 0, stiffness: 200, dampingRatio: 0.8) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final LiquidSpring _level;

  /// Rings longer than the recipe's surface, so the slosh lasts.
  final LiquidSpring _surface = LiquidSpring(
    0,
    stiffness: 300,
    dampingRatio: 0.11,
  );

  /// How far below the brim a lit tile's liquid rides while the shade
  /// moves it, as a fraction of its height.
  final LiquidSpring _slack = LiquidSpring(
    0,
    stiffness: 100,
    dampingRatio: 0.42,
  );

  /// The fastest the surface is ever kicked, in pixels per second, and the
  /// fastest the liquid rises back to the brim, in heights per second.
  static const double _calmSwing = 90;
  static const double _calmRise = 1.5;

  bool _arriving = false;
  double _time = 0;
  double _height = 62;
  double centre = 0.5;
  bool reduced = false;

  /// Whether the tile shows any dry glass and any liquid.
  late final ValueNotifier<_PourPhase> phase = ValueNotifier(_phaseNow());

  /// The surface of the current frame, kept for the clippers and the
  /// painter that all ask for it.
  List<Offset>? _points;
  Size _pointsSize = Size.zero;

  double get level =>
      (_level.value - math.max(0.0, _slack.value)).clamp(0.0, 1.0).toDouble();

  _PourPhase _phaseNow() {
    final level = this.level;
    return _PourPhase(dry: level < 1, wet: level > 0);
  }

  /// The liquid moved: drops the kept surface and tells the clippers, the
  /// painter and, when it changed, the tile.
  void _moved() {
    _points = null;
    final now = _phaseNow();
    if (now != phase.value) phase.value = now;
    notifyListeners();
  }

  double get surface => _surface.value;
  double get time => _time;

  void turn(bool active, {required double at}) {
    centre = at;
    _level.target = active ? 1 : 0;
    if (reduced) {
      _level.settle();
      _surface.set(0);
      _moved();
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// The shade moved the tile: [amount] is how far it is revealed and
  /// [change] the step it just took.
  void stir(double amount, double change, {required bool fromEmpty}) {
    if (_level.target < 1) return;
    if (amount <= 0 || amount >= 1) {
      _arriving = false;
      _slack.target = 0;
    } else {
      // Arriving, the liquid comes in half full and stays there until the
      // tile is in, then rises to the brim.
      if (fromEmpty) {
        _arriving = true;
        _slack.value = 0.5;
      }
      _slack.target = _arriving ? 0.5 : 0.22;
      // Each step tugs the surface, but never past a gentle swing: a quick
      // swipe that opens the shade in a few frames sloshes no harder than
      // a slow one.
      _surface.velocity = (_surface.velocity + change * 900)
          .clamp(-_calmSwing, _calmSwing)
          .toDouble();
    }
    if (reduced) {
      _slack.settle();
      _surface.set(0);
      _moved();
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// The liquid below its surface, or with [liquid] false the dry glass
  /// above it.
  Path region(Size size, {required bool liquid}) {
    _height = size.height;
    final points = _surfaceLine(size);
    if (points.length == 2 && (points[0].dy - points[1].dy).abs() < 1e-4) {
      final y = points[0].dy;
      return Path()..addRect(
        liquid
            ? Rect.fromLTRB(0, y, size.width, size.height)
            : Rect.fromLTRB(0, 0, size.width, y),
      );
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    final edge = liquid ? size.height : 0.0;
    return path
      ..lineTo(size.width, edge)
      ..lineTo(0, edge)
      ..close();
  }

  /// The liquid's surface, left to right. Waves are sized in pixels, so a
  /// wide tile sloshes like a wide container: a taller swell where the tap
  /// landed, a tilt, and waves running across it.
  List<Offset> _surfaceLine(Size size) {
    final kept = _points;
    if (kept != null && size == _pointsSize) return kept;
    final width = size.width;
    final y = size.height * (1 - level);
    // A full or empty tile has no surface to show.
    final calm = math.min(1.0, math.min(level, 1 - level) * 6);
    final scale = (width / 76).clamp(1.0, 2.0);
    final bulge = surface * calm * scale;
    if (bulge.abs() < 0.05) {
      _pointsSize = size;
      return _points = [Offset(0, y), Offset(width, y)];
    }
    final tilt = bulge.abs() * 0.4 * math.sin(_time * 22);
    final wave = bulge.abs() * 0.3;
    final spread = (width * 0.22).clamp(14.0, 26.0);
    final steps = width > 120 ? 12 : 8;
    final points = <Offset>[];
    for (var i = 0; i <= steps; i += 1) {
      final t = i / steps;
      final x = width * t;
      final distance = (x - centre * width) / spread;
      final top =
          y -
          bulge * math.exp(-distance * distance / 2) +
          tilt * (1 - 2 * t) +
          wave * math.sin(x / 9 - _time * 9);
      points.add(Offset(x, top));
    }
    _pointsSize = size;
    return _points = points;
  }

  void _tick(Duration elapsed) {
    final dt = _last == Duration.zero
        ? 1 / 120
        : ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _last = elapsed;
    final prevLevel = level;
    final prevPhase = phase.value;
    _time += dt;
    _level.step(dt);
    _slack.step(dt);
    _slack.velocity = _slack.velocity.clamp(-_calmRise, _calmRise).toDouble();
    // A small tile sloshes less than a tall bar.
    _surface.target = LiquidTuning.surfaceTarget(
      (_level.velocity - _slack.velocity) * _height * 0.6,
    );
    _surface.step(dt);
    final nextLevel = level;
    final visibleSurface = nextLevel > 0 && nextLevel < 1;
    final levelResting = _level.resting(0.002) && _slack.resting(0.002);
    if (levelResting && (!visibleSurface || _surface.resting(0.05))) {
      _level.settle();
      _slack.settle();
      _surface.settle();
      _ticker.stop();
      if (visibleSurface || level != prevLevel || _phaseNow() != prevPhase) {
        _moved();
      }
      return;
    }
    // A full or empty tile shows no surface wave (calm == 0), so skip
    // repaints while consecutive frames stay clamped to the same end.
    final nowPhase = _phaseNow();
    if (visibleSurface || nextLevel != prevLevel || nowPhase != prevPhase) {
      _moved();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    phase.dispose();
    super.dispose();
  }
}

@immutable
class _PourPhase {
  const _PourPhase({required this.dry, required this.wet});

  final bool dry;
  final bool wet;

  @override
  bool operator ==(Object other) =>
      other is _PourPhase && other.dry == dry && other.wet == wet;

  @override
  int get hashCode => Object.hash(dry, wet);
}

class _PourClipper extends CustomClipper<Path> {
  _PourClipper(this.pour, {required this.liquid}) : super(reclip: pour);

  final _TilePour pour;
  final bool liquid;

  @override
  Path getClip(Size size) => pour.region(size, liquid: liquid);

  @override
  bool shouldReclip(_PourClipper oldClipper) =>
      oldClipper.pour != pour || oldClipper.liquid != liquid;
}

class _TileSurfacePainter extends CustomPainter {
  _TileSurfacePainter(this.pour, this.colors, this.radius)
    : super(repaint: pour);

  final _TilePour pour;
  final _TileSurfaceColors colors;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(math.min(radius, size.shortestSide / 2)),
    );
    final level = pour.level;
    if (level >= 1) {
      canvas.drawRRect(shape, Paint()..color = colors.on);
    } else {
      canvas.drawRRect(shape, Paint()..color = colors.off);
      if (level > 0) {
        canvas.save();
        canvas.clipRRect(shape);
        canvas.drawPath(
          pour.region(size, liquid: true),
          Paint()..color = colors.on,
        );
        canvas.restore();
      }
    }
    final border = Color.lerp(
      colors.offBorder ?? colors.off.withValues(alpha: 0),
      colors.onBorder ?? colors.on.withValues(alpha: 0),
      level,
    )!;
    if (border.a > 0) {
      canvas.drawRRect(
        shape.deflate(colors.borderWidth / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = colors.borderWidth
          ..color = border,
      );
    }
  }

  @override
  bool shouldRepaint(_TileSurfacePainter oldDelegate) =>
      oldDelegate.pour != pour ||
      oldDelegate.colors != colors ||
      oldDelegate.radius != radius;
}

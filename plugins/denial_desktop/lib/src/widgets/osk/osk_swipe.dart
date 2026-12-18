part of 'shell_osk_panel.dart';

/// A finger that swipes across the letters.
extension _OskSwipe on _ShellOskPanelState {
  /// The finger swipes from here on: its key does not type, and the trail
  /// starts where it landed.
  void _startSwipe(_Touch touch) {
    touch.swiping = true;
    touch.done = true;
    touch.swipeKey = _geometry?.keyAt(touch.path!.last.position)?.spec;
    touch.longPress?.cancel();
    touch.longPress = null;
    _pressed.lift(touch.key.spec, heldFor: _PressedKeys.minimum);
    _popup.value = null;
    _trail.begin([for (final sample in touch.path!) sample.position]);
  }

  /// Sends the swiped path, in the units of [ShellOskSwipe].
  void _sendSwipe(List<({Offset position, Duration time})> path) {
    final geometry = _geometry;
    final onSwipe = widget.onSwipe;
    if (geometry == null || onSwipe == null || geometry.rows.isEmpty) return;
    final top = geometry.rows.first;
    if (top.isEmpty) return;
    final origin = top.first.rect.center;
    final start = path.first.time;
    final milliseconds = <int>[];
    var last = 0;
    for (final sample in path) {
      last = math.max(last, (sample.time - start).inMilliseconds);
      milliseconds.add(last);
    }
    // Suggestions for the word before belong to it no more.
    _requestedWord = null;
    _prediction = null;
    _swiped = null;
    _strip.value = const _StripSuggestions.empty();
    final serial = ++_predictionSerial;
    _pendingSwipeSerial = serial;
    _pendingSwipeShift = _shift;
    onSwipe(
      ShellOskSwipe(
        serial: serial,
        // A split keyboard's path as on the unsplit board the decoder
        // knows: the gap between the halves is one key gap there.
        x: [
          for (final sample in path)
            (geometry.toUnsplit(sample.position) - origin.dx) / geometry.pitch,
        ],
        y: [
          for (final sample in path)
            (sample.position.dy - origin.dy) / geometry.rowPitch,
        ],
        milliseconds: milliseconds,
      ),
    );
  }
}

/// The points a swiping finger passed and when, oldest first. Each fades
/// out [fade] after the finger passed it, the rest of the trail once the
/// finger lifts.
class _SwipeTrail extends ChangeNotifier {
  static const fade = Duration(milliseconds: 400);

  final _clock = Stopwatch()..start();
  final points = <({Offset position, Duration at})>[];

  /// A finger still draws the trail.
  bool drawing = false;

  Duration get now => _clock.elapsed;

  void begin(List<Offset> positions) {
    points.clear();
    final at = now;
    for (final position in positions) {
      points.add((position: position, at: at));
    }
    drawing = true;
    notifyListeners();
  }

  void add(Offset position) {
    points.add((position: position, at: now));
    notifyListeners();
  }

  void end() {
    drawing = false;
    notifyListeners();
  }

  void clear() {
    if (points.isEmpty && !drawing) return;
    points.clear();
    drawing = false;
    notifyListeners();
  }

  /// Drops the points that faded out; true while something still shows.
  bool prune() {
    final oldest = now - fade;
    final faded = points.indexWhere((point) => point.at > oldest);
    if (faded < 0) {
      points.clear();
    } else if (faded > 0) {
      // Keep the last faded point: the oldest segment ends there.
      points.removeRange(0, faded - 1);
    }
    notifyListeners();
    return drawing || points.isNotEmpty;
  }
}

/// Draws a [_SwipeTrail], ticking while any of it shows so it fades even
/// when the finger rests.
class _SwipeTrailLayer extends StatefulWidget {
  const _SwipeTrailLayer({required this.trail, required this.color});

  final _SwipeTrail trail;
  final Color color;

  @override
  State<_SwipeTrailLayer> createState() => _SwipeTrailLayerState();
}

class _SwipeTrailLayerState extends State<_SwipeTrailLayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) {
    if (!widget.trail.prune()) _ticker.stop();
  });

  @override
  void initState() {
    super.initState();
    widget.trail.addListener(_changed);
  }

  @override
  void didUpdateWidget(_SwipeTrailLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trail != widget.trail) {
      oldWidget.trail.removeListener(_changed);
      widget.trail.addListener(_changed);
    }
  }

  void _changed() {
    final trail = widget.trail;
    if ((trail.drawing || trail.points.isNotEmpty) && !_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    widget.trail.removeListener(_changed);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SwipeTrailPainter(widget.trail, widget.color));
}

class _SwipeTrailPainter extends CustomPainter {
  _SwipeTrailPainter(this.trail, this.color) : super(repaint: trail);

  final _SwipeTrail trail;
  final Color color;

  static const double _baseHalfWidth = 6.2;
  static const double _speedBoost = 2.4;

  /// The trail's live points, smoothed, with long segments cut into
  /// short ones: the spine the ribbon is built around.
  static List<({Offset pos, double life, double speed})> _spine(
    List<({Offset position, Duration at})> raw,
    Duration now,
    double fade,
  ) {
    // 1. Keep live points, deduplicating jittery near-identical samples while
    //    always preserving the leading fingertip.
    final live = <({Offset pos, double life, double speed})>[];
    for (var i = 0; i < raw.length; i++) {
      final p = raw[i];
      final life = (1.0 - (now - p.at).inMicroseconds / fade).clamp(0.0, 1.0);
      if (life <= 0.0 && i < raw.length - 1) continue;
      if (live.isNotEmpty) {
        final prev = live.last;
        final dist = (p.position - prev.pos).distance;
        if (dist < 2.2 && i < raw.length - 1) continue;
        final dtMs = math.max(
          1.0,
          (p.at - raw[math.max(0, i - 1)].at).inMicroseconds / 1000.0,
        );
        final speed = ((dist / dtMs - 0.3) / 1.8).clamp(0.0, 1.0);
        live.add((pos: p.position, life: life, speed: speed));
      } else {
        live.add((pos: p.position, life: life, speed: 0.0));
      }
    }
    if (live.length < 2) return const [];

    // 2. Smooth interior spine points and subdivide long segments for a fluid
    //    curved blade arc.
    final smoothed = <({Offset pos, double life, double speed})>[live.first];
    for (var i = 1; i < live.length - 1; i++) {
      final prev = live[i - 1];
      final cur = live[i];
      final next = live[i + 1];
      final pos = Offset(
        0.25 * prev.pos.dx + 0.5 * cur.pos.dx + 0.25 * next.pos.dx,
        0.25 * prev.pos.dy + 0.5 * cur.pos.dy + 0.25 * next.pos.dy,
      );
      final speed = 0.25 * prev.speed + 0.5 * cur.speed + 0.25 * next.speed;
      smoothed.add((pos: pos, life: cur.life, speed: speed));
    }
    smoothed.add(live.last);

    final spine = <({Offset pos, double life, double speed})>[smoothed.first];
    for (var i = 1; i < smoothed.length; i++) {
      final a = smoothed[i - 1];
      final b = smoothed[i];
      final dist = (b.pos - a.pos).distance;
      if (dist > 14.0) {
        final steps = (dist / 12.0).ceil().clamp(2, 6);
        for (var s = 1; s < steps; s++) {
          final t = s / steps;
          spine.add((
            pos: Offset.lerp(a.pos, b.pos, t)!,
            life: a.life + (b.life - a.life) * t,
            speed: a.speed + (b.speed - a.speed) * t,
          ));
        }
      }
      spine.add(b);
    }

    return spine;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final raw = trail.points;
    if (raw.length < 2) return;
    final now = trail.now;
    final fade = _SwipeTrail.fade.inMicroseconds.toDouble();

    final spine = _spine(raw, now, fade);
    final n = spine.length;
    if (n < 2) return;

    // 3. Compute cumulative arc length and unit normals along the spine.
    final arc = List<double>.filled(n, 0.0);
    for (var i = 1; i < n; i++) {
      arc[i] = arc[i - 1] + (spine[i].pos - spine[i - 1].pos).distance;
    }
    final totalArc = arc.last;
    if (totalArc < 1.0) return;

    final normals = List<Offset>.filled(n, Offset.zero);
    for (var i = 0; i < n; i++) {
      final prev = spine[i > 0 ? i - 1 : i].pos;
      final next = spine[i + 1 < n ? i + 1 : i].pos;
      var tangent = next - prev;
      var len = tangent.distance;
      if (len < 1e-3 && i > 0) {
        tangent = spine[i].pos - spine[i - 1].pos;
        len = tangent.distance;
      }
      if (len < 1e-3) {
        normals[i] = i > 0 ? normals[i - 1] : const Offset(0, 1);
      } else {
        normals[i] = Offset(-tangent.dy / len, tangent.dx / len);
      }
    }

    // 4. Build tapered blade ribbon helper: needle tail -> swelling speed-
    //    reactive blade belly -> razor leading point.
    Path buildRibbon({
      required double widthScale,
      required double minLife,
      required double power,
    }) {
      final left = <Offset>[];
      final right = <Offset>[];
      final tipWindow = math.min(26.0, totalArc * 0.22);
      for (var i = 0; i < n; i++) {
        final s = spine[i];
        if (s.life < minLife && i < n - 1) continue;
        final normLife = ((s.life - minLife) / (1.0 - minLife)).clamp(0.0, 1.0);
        final tail = math.pow(normLife, power).toDouble();
        final distFromTip = totalArc - arc[i];
        final head = tipWindow > 0.5
            ? (distFromTip / tipWindow).clamp(0.0, 1.0)
            : 1.0;
        // Smooth blade tip swell: 0 at exact tip, sharp curve to 1 just behind.
        final tipProfile = math.sqrt(head);
        final halfW =
            (_baseHalfWidth + _speedBoost * s.speed) *
            widthScale *
            tail *
            tipProfile;
        final off = normals[i] * halfW;
        left.add(s.pos + off);
        right.add(s.pos - off);
      }
      final path = Path();
      if (left.length < 2) return path;
      path.moveTo(left.first.dx, left.first.dy);
      for (var i = 1; i < left.length; i++) {
        path.lineTo(left[i].dx, left[i].dy);
      }
      for (var i = right.length - 1; i >= 0; i--) {
        path.lineTo(right[i].dx, right[i].dy);
      }
      path.close();
      return path;
    }

    final headLife = spine.last.life;
    final baseAlpha = color.a * headLife.clamp(0.0, 1.0);

    // Pass 1: Soft outer energy aura.
    final auraPath = buildRibbon(widthScale: 1.75, minLife: 0.0, power: 1.35);
    canvas.drawPath(
      auraPath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: baseAlpha * 0.34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.5),
    );

    // Pass 2: Main slash ribbon (unified filled polygon, zero joint dots).
    final bladePath = buildRibbon(widthScale: 1.0, minLife: 0.0, power: 1.45);
    canvas.drawPath(
      bladePath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: baseAlpha * 0.88),
    );

    // Pass 3: Luminous white-hot inner edge along the newest 68% of the arc.
    const white = Color(0xFFFFFFFF);
    final coreColor = Color.lerp(color, white, 0.76) ?? white;
    final corePath = buildRibbon(widthScale: 0.38, minLife: 0.32, power: 1.25);
    canvas.drawPath(
      corePath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = coreColor.withValues(alpha: baseAlpha * 0.92),
    );

    // Subtle glint right at the cutting edge while the finger is moving.
    if (trail.drawing && headLife > 0.5) {
      final tip = spine.last.pos;
      canvas.drawCircle(
        tip,
        5.0 + 2.0 * spine.last.speed,
        Paint()
          ..color = coreColor.withValues(alpha: baseAlpha * 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
      );
    }
  }

  @override
  bool shouldRepaint(_SwipeTrailPainter oldDelegate) =>
      oldDelegate.trail != trail || oldDelegate.color != color;
}

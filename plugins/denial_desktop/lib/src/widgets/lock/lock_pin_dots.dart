part of 'lock_screen_layer.dart';

/// One dot per digit. A new digit pops its dot full with a ripple; a deleted
/// digit drains its dot with a small bump, the last first when several go at
/// once. Each dot repaints only its own layer.
class _PinDots extends StatefulWidget {
  const _PinDots({
    required this.length,
    required this.filled,
    required this.error,
  });

  final int length;
  final int filled;
  final bool error;

  @override
  State<_PinDots> createState() => _PinDotsState();
}

class _PinDotsState extends State<_PinDots> {
  /// Dots drained by the last change wait this long per dot after them.
  static const Duration _stagger = Duration(milliseconds: 45);

  late int _previous = widget.filled;

  @override
  void didUpdateWidget(covariant _PinDots oldWidget) {
    super.didUpdateWidget(oldWidget);
    _previous = oldWidget.filled;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final ground = _PinInk.surfaceOf(context);
    final theme = context.shellTheme;
    final ink = widget.error
        ? theme.inkOn(ShellTelemetryColors.danger, [ground])
        : _PinInk.of(context);
    return Semantics(
      label: context.l10n.lockPinProgress(widget.filled, widget.length),
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: ink),
          duration: still ? Duration.zero : const Duration(milliseconds: 150),
          builder: (context, ink, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < widget.length; index++)
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.shellTokens.lock.dotSpacing,
                  ),
                  child: _PinDot(
                    filled: index < widget.filled,
                    ink: ink!,
                    // An empty dot is all outline.
                    rest: theme.fadedInk(ink, 0.55, [ground]),
                    still: still,
                    drainDelay: index < _previous
                        ? _stagger * (_previous - 1 - index)
                        : Duration.zero,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinDot extends StatefulWidget {
  const _PinDot({
    required this.filled,
    required this.ink,
    required this.rest,
    required this.still,
    required this.drainDelay,
  });

  final bool filled;
  final Color ink;
  final Color rest;
  final bool still;
  final Duration drainDelay;

  @override
  State<_PinDot> createState() => _PinDotState();
}

class _PinDotState extends State<_PinDot> with TickerProviderStateMixin {
  late final AnimationController _fill = MotionController(
    vsync: this,
    duration: Motion.scaled(const Duration(milliseconds: 320)),
    reverseDuration: Motion.scaled(const Duration(milliseconds: 220)),
    value: widget.filled ? 1.0 : 0.0,
  );
  late final AnimationController _ripple = MotionController(
    vsync: this,
    duration: Motion.scaled(const Duration(milliseconds: 480)),
  );
  late final Animation<double> _disc = CurvedAnimation(
    parent: _fill,
    curve: Curves.easeOutBack,
    reverseCurve: Motion.leave,
  );
  Timer? _drain;

  @override
  void didUpdateWidget(covariant _PinDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filled == widget.filled) {
      return;
    }
    _drain?.cancel();
    _drain = null;
    if (widget.still) {
      _fill.value = widget.filled ? 1.0 : 0.0;
    } else if (widget.filled) {
      _fill.forward();
      _ripple.forward(from: 0.0);
    } else if (widget.drainDelay == Duration.zero) {
      _fill.reverse();
    } else {
      _drain = Timer(widget.drainDelay, () {
        if (mounted && !widget.filled) _fill.reverse();
      });
    }
  }

  @override
  void dispose() {
    _drain?.cancel();
    _fill.dispose();
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = context.shellTokens.lock;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(look.dot),
        painter: _PinDotPainter(
          fill: _fill,
          disc: _disc,
          ripple: _ripple,
          ink: widget.ink,
          rest: widget.rest,
          stroke: look.dotStroke,
        ),
      ),
    );
  }
}

class _PinDotPainter extends CustomPainter {
  _PinDotPainter({
    required this.fill,
    required this.disc,
    required this.ripple,
    required this.ink,
    required this.rest,
    required this.stroke,
  }) : super(repaint: Listenable.merge([fill, ripple]));

  final AnimationController fill;
  final Animation<double> disc;
  final Animation<double> ripple;
  final Color ink;

  /// The outline of a dot that is empty.
  final Color rest;

  /// The outline's and ripple's width.
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final level = fill.value;
    // Draining, the outline bumps out once as the ink leaves it.
    final bump = fill.status == AnimationStatus.reverse
        ? math.sin(math.pi * level) * 0.18
        : 0.0;
    final outline = radius * (0.84 + 0.16 * level + bump) - stroke / 2;
    canvas.drawCircle(
      center,
      outline,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Color.lerp(rest, ink, level)!,
    );
    final discRadius = radius * disc.value;
    if (discRadius > 0.0) {
      canvas.drawCircle(
        center,
        discRadius,
        Paint()
          ..isAntiAlias = true
          ..color = ink.withValues(alpha: ink.a * level.clamp(0.0, 1.0)),
      );
    }
    final wave = ripple.value;
    if (wave > 0.0 && wave < 1.0) {
      final fade = (1.0 - wave) * (1.0 - wave);
      canvas.drawCircle(
        center,
        radius * (1.0 + 1.2 * Motion.standard.transform(wave)),
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = ink.withValues(alpha: ink.a * 0.5 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PinDotPainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.disc != disc ||
      oldDelegate.ripple != ripple ||
      oldDelegate.ink != ink ||
      oldDelegate.rest != rest ||
      oldDelegate.stroke != stroke;
}

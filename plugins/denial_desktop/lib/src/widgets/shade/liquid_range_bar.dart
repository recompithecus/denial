import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;

import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show HapticsService, hapticsServiceProvider;

import '../liquid/liquid.dart';
import '../liquid/water_reveal.dart' show LiquidRevealScope;
import 'liquid_bar_detent.dart';
import 'liquid_bar_steps.dart';
import 'shade_reference_geometry.dart';

export 'liquid_bar_detent.dart' show LiquidBarDetent;

part 'liquid_range_bar_painter.dart';

/// The shade's vertical brightness and volume slider, filled with liquid
/// as the volume indicator is (`docs/LIQUID_MOTION.md`).
///
/// A finger moves the level from where it was, directly; a tap pours it to
/// the tapped height. Past either end the bar stretches like rubber. A
/// change from elsewhere pours in and tugs the bar toward it, and when the
/// shade reveals the bar the level pours up from empty.
///
/// With a [detent], the level stops partway down on its way (see
/// [LiquidBarDetent]).
///
/// Without a [value], nothing reports the level: the bar shows empty and
/// dimmed, reads as unavailable and takes no input but a long press.
///
/// A finger held still on the bar is a long press: [onLongPress] runs and
/// the level stays where it was.
class LiquidRangeBar extends StatefulWidget {
  const LiquidRangeBar({
    super.key,
    required this.icon,
    required this.value,
    required this.trackColor,
    required this.onChanged,
    required this.onChangeEnd,
    this.onChangeStart,
    this.onLongPress,
    this.iconScale = 1,
    this.least = 0,
    this.valueText,
    this.readout,
    this.steps,
    this.detent,
  });

  final IconData icon;
  final double? value;
  final Color trackColor;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback? onChangeStart;
  final VoidCallback? onLongPress;
  final double iconScale;

  /// The lowest level that can be set.
  final double least;

  /// What a level reads as to a screen reader; a percentage without it.
  final String Function(double value)? valueText;

  /// The number the bar shows under the finger; the percentage without it.
  final String Function(double value)? readout;

  /// Stops for a discrete slider, instead of a continuous drag.
  final LiquidBarSteps? steps;
  final LiquidBarDetent? detent;

  /// The size of the icon at [iconScale].
  static double iconSize(double iconScale) => 24 * iconScale;

  /// How far above the bar's bottom the icon's centre is at [iconScale]: the
  /// line that the icons of all bars share.
  static double iconInset(double iconScale) =>
      math.max(22.0, 5 + iconSize(iconScale) / 2);

  @override
  State<LiquidRangeBar> createState() => _LiquidRangeBarState();
}

class _LiquidRangeBarState extends State<LiquidRangeBar>
    with SingleTickerProviderStateMixin {
  double get _step => widget.steps?.increment ?? 0.05;

  double _level(double raw) =>
      widget.steps?.snap(raw) ?? raw.clamp(widget.least, 1.0).toDouble();

  /// A drag starts after this much travel; the travel before it counts.
  static const double _touchSlop = 4;

  /// Rubber reach inside the grid, where the gutter is narrow.
  static const double _reach = 12;

  late final _LiquidBarMotion _motion = _LiquidBarMotion(
    this,
    widget.value ?? 0,
  );
  ValueListenable<double>? _reveal;
  double _revealValue = 0;
  double _dragStart = 0;
  double _dragTravel = 0;
  DetentDrag? _detentDrag;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _motion.detent = widget.detent?.at;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = liquidMotionReducedOf(context);
    final reveal = LiquidRevealScope.maybeOf(context);
    if (reveal != _reveal) {
      _reveal?.removeListener(_revealChanged);
      _reveal = reveal?..addListener(_revealChanged);
      _revealValue = reveal?.value ?? 1;
    }
  }

  @override
  void didUpdateWidget(covariant LiquidRangeBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.detent = widget.detent?.at;
    // While the finger holds the bar, the value coming back is its own.
    if (!_dragging) _motion.pour(widget.value ?? 0, tug: true);
  }

  @override
  void dispose() {
    _reveal?.removeListener(_revealChanged);
    _motion.dispose();
    super.dispose();
  }

  void _revealChanged() {
    final value = _reveal!.value;
    // Once the bead has stretched into the bar, the level pours up.
    if (_revealValue < 0.6 && value >= 0.6 && !_dragging) {
      _motion.pourFromEmpty(widget.value ?? 0);
    }
    _revealValue = value;
  }

  void _dragStarted(DragStartDetails details) {
    _dragging = true;
    _dragStart = _motion.target;
    _dragTravel = 0;
    final detent = widget.detent;
    _detentDrag = detent == null ? null : DetentDrag(detent, _dragStart);
    widget.onChangeStart?.call();
    _motion.grab(true);
  }

  void _dragUpdated(DragUpdateDetails details, double height) {
    final drag = _detentDrag;
    if (drag == null) {
      _dragTravel += details.delta.dy;
      final raw = _dragStart - _dragTravel / math.max(1.0, height);
      final value = _level(raw);
      if (widget.steps != null && value == _motion.target) return;
      _motion.follow(
        widget.steps == null ? raw : value,
        height,
        _reach,
        widget.least,
      );
      widget.onChanged(value);
      return;
    }
    final crossing = drag.move(details.delta.dy, height);
    // The stretch lets go from where the pull left it.
    if (crossing == DetentCrossing.brokeThrough) _motion.breakThrough();
    // Held at the stop, the bar stretches down toward the finger, as it
    // does past an end; without liquid motion it only waits.
    _motion.follow(
      drag.value,
      height,
      _reach,
      widget.least,
      held: _motion.reduced ? 0 : -drag.detent.stretch(drag.pull),
      tension: drag.tension,
    );
    switch (crossing) {
      case DetentCrossing.brokeThrough:
        _haptics.tick();
      case DetentCrossing.crossedUp:
        _haptics.textureTick();
      case DetentCrossing.none:
    }
    widget.onChanged(drag.value.clamp(widget.least, 1.0).toDouble());
  }

  /// The tick of the stop: a tap when the level breaks through it, a
  /// fainter one as it passes going up.
  HapticsService get _haptics => ProviderScope.containerOf(
    context,
    listen: false,
  ).read(hapticsServiceProvider);

  /// A level set at once that crosses the stop ticks as a drag does.
  void _crossed(double from, double to) {
    final at = widget.detent?.at;
    if (at == null || (from < at) == (to < at)) return;
    to < at ? _haptics.tick() : _haptics.textureTick();
  }

  void _dragEnded() {
    if (!_dragging) return;
    _dragging = false;
    _motion.release();
    widget.onChangeEnd(_motion.target);
  }

  void _tapped(TapUpDetails details, double height) {
    if (height <= 0) return;
    final value = _level(1 - details.localPosition.dy / height);
    if (widget.steps != null && value == _motion.target) return;
    widget.onChangeStart?.call();
    _crossed(_motion.target, value);
    _motion.pour(value, tug: true);
    widget.onChanged(value);
    widget.onChangeEnd(value);
  }

  void _adjust(double delta) {
    var next = _level(_motion.target + delta);
    final at = widget.detent?.at;
    // The stop: one step down lands on it, the next goes past.
    if (at != null && delta < 0 && _motion.target > at + 1e-4 && next < at) {
      next = at;
    }
    if (next == _motion.target) return;
    widget.onChangeStart?.call();
    _crossed(_motion.target, next);
    _motion.pour(next, tug: true);
    widget.onChanged(next);
    widget.onChangeEnd(next);
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _adjust(-event.scrollDelta.dy.sign * _step),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final states = theme.tokens.states;
    final available = widget.value != null;
    Color dim(Color color) =>
        available ? color : color.withValues(alpha: color.a * 0.45);
    final track = states.opaqueTiers
        ? theme.surface(ShellSurfaceTier.tier1)
        : theme.cardColor(widget.trackColor);
    // A theme that keeps the accent for what is on fills the bar in ink.
    final palette = _LiquidBarColors(
      track: dim(track),
      rim: dim(
        states.inFlowOutlines
            ? colors.hairlineSoft
            : colors.hairlineSoft.withValues(alpha: 0),
      ),
      fill: dim(theme.level),
      ink: dim(theme.inkOn(colors.panelText, [colors.panelBackground, track])),
      inkOnFill: dim(theme.onLevel),
      weight: context.textWeight(FontWeight.w600),
      family: theme.paintedFontFamily,
    );
    String read(double value) =>
        widget.valueText?.call(value) ?? '${(value * 100).round()}%';
    final level = _motion.target;
    final media = MediaQuery.of(context);
    final bar = LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final radius = theme.scaledRadius(ShadeReferenceGeometry.cardRadius);
        return Listener(
          onPointerSignal: _handlePointerSignal,
          // A short slop: the bar answers almost at once, and the travel
          // before the drag starts still counts.
          child: MediaQuery(
            data: media.copyWith(
              gestureSettings: const DeviceGestureSettings(
                touchSlop: _touchSlop,
              ),
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (details) => _tapped(details, height),
              onLongPress: widget.onLongPress,
              onVerticalDragStart: _dragStarted,
              onVerticalDragUpdate: (details) => _dragUpdated(details, height),
              onVerticalDragEnd: (_) => _dragEnded(),
              onVerticalDragCancel: _dragEnded,
              child: RepaintBoundary(
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    _LiquidBarOuter(
                      motion: _motion,
                      boxSize: constraints.biggest,
                      grouped: BackdropGroup.of(context) != null,
                      canBlur: theme.effectivePanelOpacity < 1,
                      radius: radius,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _LiquidBarPainter(
                            motion: _motion,
                            colors: palette,
                            radius: radius,
                            icon: widget.icon,
                            icons: ShellIconScope.of(context),
                            belowIcon: widget.detent?.belowIcon,
                            readout: widget.readout,
                            steps: widget.steps,
                            iconSize: LiquidRangeBar.iconSize(widget.iconScale),
                            iconInset: LiquidRangeBar.iconInset(
                              widget.iconScale,
                            ),
                            textDirection: Directionality.of(context),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!available) {
      final dimmed = IgnorePointer(child: bar);
      return Semantics(
        slider: true,
        enabled: false,
        value: context.l10n.commonUnavailable,
        child: widget.onLongPress == null
            ? dimmed
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: widget.onLongPress,
                child: dimmed,
              ),
      );
    }
    return Semantics(
      slider: true,
      value: read(level),
      increasedValue: read((level + _step).clamp(0.0, 1.0)),
      decreasedValue: read((level - _step).clamp(0.0, 1.0)),
      onIncrease: () => _adjust(_step),
      onDecrease: () => _adjust(-_step),
      child: bar,
    );
  }
}

class _LiquidBarOuter extends StatefulWidget {
  const _LiquidBarOuter({
    required this.motion,
    required this.boxSize,
    required this.grouped,
    required this.canBlur,
    required this.radius,
    required this.child,
  });

  final _LiquidBarMotion motion;
  final Size boxSize;
  final bool grouped;
  final bool canBlur;
  final double radius;
  final Widget child;

  @override
  State<_LiquidBarOuter> createState() => _LiquidBarOuterState();
}

class _LiquidBarOuterState extends State<_LiquidBarOuter> {
  late Rect _shape = widget.motion.shape(widget.boxSize);
  late bool _full = widget.motion.level >= 1;

  @override
  void initState() {
    super.initState();
    widget.motion.addListener(_onMotion);
  }

  @override
  void didUpdateWidget(covariant _LiquidBarOuter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion != widget.motion) {
      oldWidget.motion.removeListener(_onMotion);
      widget.motion.addListener(_onMotion);
    }
    if (oldWidget.motion != widget.motion ||
        oldWidget.boxSize != widget.boxSize) {
      _shape = widget.motion.shape(widget.boxSize);
      _full = widget.motion.level >= 1;
    }
  }

  @override
  void dispose() {
    widget.motion.removeListener(_onMotion);
    super.dispose();
  }

  void _onMotion() {
    final nextShape = widget.motion.shape(widget.boxSize);
    final nextFull = widget.motion.level >= 1;
    if (nextShape != _shape || nextFull != _full) {
      setState(() {
        _shape = nextShape;
        _full = nextFull;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fromRect(
      rect: _shape,
      // The bar paints above its glass, as the tiles do,
      // not inside the blur's own pass.
      child: ShellBackdropBlur(
        grouped: widget.grouped,
        blur: !_full && widget.canBlur,
        borderRadius: BorderRadius.circular(
          math.min(widget.radius, _shape.shortestSide / 2),
        ),
        child: widget.child,
      ),
    );
  }
}

@immutable
class _LiquidBarColors {
  const _LiquidBarColors({
    required this.track,
    required this.rim,
    required this.fill,
    required this.ink,
    required this.inkOnFill,
    required this.weight,
    required this.family,
  });

  final Color track;
  final Color rim;
  final Color fill;
  final Color ink;
  final Color inkOnFill;
  final FontWeight weight;
  final String? family;

  @override
  bool operator ==(Object other) =>
      other is _LiquidBarColors &&
      other.track == track &&
      other.rim == rim &&
      other.fill == fill &&
      other.ink == ink &&
      other.inkOnFill == inkOnFill &&
      other.weight == weight &&
      other.family == family;

  @override
  int get hashCode =>
      Object.hash(track, rim, fill, ink, inkOnFill, weight, family);
}

class _LiquidBarMotion extends ChangeNotifier {
  _LiquidBarMotion(TickerProvider vsync, double value)
    : _level = LiquidTuning.level(value.clamp(0.0, 1.0).toDouble()) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final LiquidSpring _level;
  final LiquidSpring _surface = LiquidTuning.surface();
  final LiquidSpring _stretch = LiquidTuning.stretch();
  final LiquidSpring _grabbed = LiquidTuning.grab();

  /// Below the stop (1) or above it (0), for the icon; and the notches'
  /// flash when the level breaks through. Both settle in about 180 ms.
  final LiquidSpring _below = LiquidSpring(0, stiffness: 1220, dampingRatio: 1);
  final LiquidSpring _flash = LiquidSpring(0, stiffness: 1220, dampingRatio: 1);
  double _time = 0;
  double _frameDt = 1 / 120;
  double _height = 140;
  double _tension = 0;
  bool _dragging = false;

  /// The stretch rings after a break while the finger still holds the bar.
  bool _ringing = false;
  double? _detent;
  bool reduced = false;

  double get level => _level.value.clamp(0.0, 1.0).toDouble();
  double get target => _level.target.clamp(0.0, 1.0).toDouble();
  double get surface => _surface.value;
  double get grabbed => _grabbed.value;
  double get time => _time;

  /// Where the bar's stop is, if it has one.
  double? get detent => _detent;
  set detent(double? at) {
    if (at == _detent) return;
    _detent = at;
    _below.set(_isBelow ? 1 : 0);
    notifyListeners();
  }

  bool get _isBelow => _detent != null && _level.target < _detent!;
  double get below => _below.value.clamp(0.0, 1.0).toDouble();

  /// How hard the finger pulls on the stop, or the flash of its letting
  /// go: 0 to 1.
  double get tension => math.max(_tension, _flash.value).clamp(0.0, 1.0);

  void pour(double value, {bool tug = false}) {
    final next = value.clamp(0.0, 1.0).toDouble();
    final change = next - _level.target;
    if (change.abs() < 0.001) return;
    _level.target = next;
    if (tug) _stretch.velocity += change.sign * LiquidTuning.stepKick;
    _start();
  }

  void pourFromEmpty(double value) {
    _level.set(0);
    _level.target = value.clamp(0.0, 1.0).toDouble();
    _stretch.velocity += LiquidTuning.stepKick;
    _start();
  }

  void grab(bool down) {
    _dragging = down;
    _grabbed.target = down ? 1 : 0;
    _start();
  }

  /// The finger asks for [raw]; past an end the bar stretches by rubber,
  /// and at a stop by [held] pixels, pulled with [tension].
  void follow(
    double raw,
    double height,
    double reach,
    double least, {
    double held = 0,
    double tension = 0,
  }) {
    _height = height;
    _tension = tension;
    final value = raw.clamp(least, 1.0).toDouble();
    final dt = math.max(_frameDt, 1 / 240);
    _level.velocity = LiquidTuning.fingerVelocity(
      _level.velocity,
      (value - _level.value) / dt,
    );
    _level.value = value;
    _level.target = value;
    final over = raw > 1 ? raw - 1 : (raw < least ? raw - least : 0.0);
    // After a break the stretch rings back on its own.
    if (over != 0 || held != 0 || !_ringing) {
      final stretch = over != 0
          ? LiquidTuning.rubber(over * height, reach: reach)
          : held;
      _stretch
        ..value = stretch
        ..target = stretch
        ..velocity = 0;
      _ringing = false;
    }
    _start();
  }

  /// The level breaks through the stop: the stretch lets go and tugs the
  /// bar toward the break, and the notches flash.
  void breakThrough() {
    _tension = 0;
    _ringing = true;
    _stretch
      ..target = 0
      ..velocity -= LiquidTuning.limitKick;
    _surface.velocity -= 260;
    _flash
      ..value = 1
      ..target = 0
      ..velocity = 0;
    _start();
  }

  void release() {
    _dragging = false;
    _ringing = false;
    _tension = 0;
    _grabbed.target = 0;
    _stretch.target = 0;
    _start();
  }

  List<LiquidSpring> get _springs => [
    _level,
    _surface,
    _stretch,
    _grabbed,
    _below,
    _flash,
  ];

  void _start() {
    _below.target = _isBelow ? 1 : 0;
    if (reduced) {
      for (final spring in _springs) {
        spring.settle();
      }
      _surface.set(0);
      if (!_dragging) _stretch.set(0);
      notifyListeners();
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = _last == Duration.zero
        ? 1 / 120
        : ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _last = elapsed;
    _frameDt = dt;
    _time += dt;
    if (!_dragging) _level.step(dt);
    if (!_dragging || _ringing) _stretch.step(dt);
    _surface.target = LiquidTuning.surfaceTarget(_level.velocity * _height);
    _surface.step(dt);
    _grabbed.step(dt);
    _below.step(dt);
    _flash.step(dt);
    if (_dragging) _level.velocity *= LiquidTuning.fingerDecay(dt);
    notifyListeners();
    final resting =
        !_dragging &&
        _level.resting(0.0005) &&
        _surface.resting(0.05) &&
        _stretch.resting(0.05) &&
        _grabbed.resting(0.001) &&
        _below.resting(0.001) &&
        _flash.resting(0.001);
    if (resting) {
      for (final spring in _springs) {
        spring.settle();
      }
      _ticker.stop();
      notifyListeners();
    }
  }

  /// The bar now, in its own box: it swells a little under the finger and
  /// stretches past the end it is pulled at, thinning as it does.
  Rect shape(Size size) {
    _height = size.height;
    final stretch = _stretch.value;
    final swell = 3 * _grabbed.value;
    final thin = size.width * 0.03 * (stretch.abs() / 10).clamp(0.0, 1.5);
    return Rect.fromLTRB(
      -swell + thin / 2,
      -swell - math.max(0.0, stretch),
      size.width + swell - thin / 2,
      size.height + swell + math.max(0.0, -stretch),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

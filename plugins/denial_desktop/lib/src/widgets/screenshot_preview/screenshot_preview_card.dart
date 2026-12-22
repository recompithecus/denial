import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import 'screenshot_preview_parts.dart';
import 'screenshot_preview_plan.dart';
import 'screenshot_preview_state.dart';
import 'screenshot_preview_surface.dart';

/// The card's motion and gestures (DIRECTION.md §8): the thumbnail flies
/// in from what was captured, the card follows a finger 1:1, springs back
/// under the threshold and slides out past it.
abstract final class ScreenshotPreviewMotion {
  /// Thumbnail into the card, and the card leaving on time: the banner's,
  /// as long as the user's animation speed makes it.
  static Duration get enter => Motion.mobileNotificationBanner;
  static const Curve enterCurve = Curves.fastOutSlowIn;

  /// The body and the actions follow once the thumbnail is 60% there.
  static const Interval body = Interval(0.6, 1, curve: Cubic(0.2, 0.8, 0.2, 1));
  static const double actionsTravel = 8;

  /// A swipe toward the anchored side, and one down (the banner's).
  static const double sideDistance = 64;
  static const double sideVelocity = 500;
  static const double downDistance = 24;
  static const double downVelocity = 300;

  /// Movement under this is a press, not a swipe.
  static const double slop = 8;

  /// Back under the threshold: SETTLE (380, 39). Out past it: "slide out"
  /// from LIQUID_MOTION.md, k 150, ζ 1.
  static const SpringDescription settle = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 39,
  );
  static final SpringDescription slideOut = SpringDescription(
    mass: 1,
    stiffness: 150,
    damping: 2 * math.sqrt(150),
  );
}

/// The preview card for one capture.
class ScreenshotPreviewCard extends StatefulWidget {
  const ScreenshotPreviewCard({
    required this.capture,
    required this.layout,
    required this.mobile,
    required this.from,
    required this.output,
    required this.leaving,
    required this.parts,
    this.slides = false,
    required this.onEdit,
    required this.onHold,
    required this.onRelease,
    required this.onSwiped,
    required this.onLeft,
    super.key,
  });

  final ScreenshotCapture capture;
  final ScreenshotPreviewLayout layout;

  /// On the phone's screen: the surface is the phone banner's.
  final bool mobile;

  /// Where the thumbnail flies in from, relative to the output.
  final Rect from;

  /// The output the card is on, in the same units, for swiping off it.
  final Size output;

  /// Its time ran out: it slides out toward its side.
  final bool leaving;

  /// The whole card slides in from its side, thumbnail in place, instead
  /// of the thumbnail flying in from [from]: a recording's card.
  final bool slides;

  /// What the card holds beside its thumbnail, each in its rect relative to
  /// the card: the rows, or the grown card's words and rows. They enter
  /// after the thumbnail.
  final List<(Rect, Widget)> parts;

  /// A tap on the thumbnail; null without the editor.
  final VoidCallback? onEdit;
  final VoidCallback onHold;
  final VoidCallback onRelease;
  final VoidCallback onSwiped;
  final VoidCallback onLeft;

  @override
  State<ScreenshotPreviewCard> createState() => _ScreenshotPreviewCardState();
}

class _ScreenshotPreviewCardState extends State<ScreenshotPreviewCard>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: ScreenshotPreviewMotion.enter,
  );
  late final AnimationController _leave = AnimationController(
    vsync: this,
    duration: ScreenshotPreviewMotion.enter,
  );

  /// The surface's opacity, glass included: the body's entrance, then the
  /// leaving fade.
  late final Animation<double> _surfaceFade = _SurfaceFade(
    first: _enter,
    next: _leave,
    entrance: widget.slides
        ? ScreenshotPreviewMotion.enterCurve
        : ScreenshotPreviewMotion.body,
  );

  /// The card's offset under a finger and while it springs; one axis.
  late final AnimationController _drag = AnimationController.unbounded(
    vsync: this,
  );
  Axis? _axis;
  bool _swipedOut = false;
  bool _hovered = false;
  bool _pressed = false;

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  double get _toward =>
      widget.layout.side == ScreenshotPreviewSide.left ? -1 : 1;

  bool _entered = false;

  @override
  void initState() {
    super.initState();
    _drag.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entered) return;
    _entered = true;
    // With reduced motion the first frame already shows the card in place.
    if (_reduced) {
      _enter.value = 1;
    } else {
      _enter.forward();
    }
  }

  @override
  void didUpdateWidget(covariant ScreenshotPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving && !oldWidget.leaving) _slideOut();
  }

  Future<void> _slideOut() async {
    if (_reduced) {
      _leave.value = 1;
    } else {
      await _leave.animateTo(
        1,
        curve: const FlippedCurve(Curves.fastOutSlowIn),
      );
    }
    if (mounted) widget.onLeft();
  }

  void _down() {
    _pressed = true;
    widget.onHold();
  }

  void _up() {
    _pressed = false;
    if (!_hovered && !_swipedOut && _axis == null) widget.onRelease();
  }

  void _hover(bool inside) {
    _hovered = inside;
    if (inside) {
      widget.onHold();
    } else if (!_pressed && _axis == null && !_swipedOut) {
      widget.onRelease();
    }
  }

  /// Where the finger has moved the card since it landed.
  Offset _raw = Offset.zero;

  Offset get _offset => switch (_axis) {
    null => Offset.zero,
    Axis.horizontal => Offset(_drag.value, 0),
    Axis.vertical => Offset(0, _drag.value),
  };

  void _panStart(DragStartDetails details) {
    _drag.stop();
    _raw = _offset;
  }

  void _panUpdate(DragUpdateDetails details) {
    if (_swipedOut) return;
    _raw += details.delta;
    _axis ??= _raw.distance < ScreenshotPreviewMotion.slop
        ? null
        : _raw.dx.abs() > _raw.dy.abs()
        ? Axis.horizontal
        : Axis.vertical;
    // Sideways either way, down only, 1:1 with the finger.
    switch (_axis) {
      case Axis.horizontal:
        _drag.value = _raw.dx;
      case Axis.vertical:
        _drag.value = math.max(0, _raw.dy);
      case null:
        break;
    }
  }

  void _panEnd(DragEndDetails details) {
    final axis = _axis;
    if (axis == null || _swipedOut) return;
    final velocity = details.velocity.pixelsPerSecond;
    final layout = widget.layout;
    final bool out;
    final double target;
    final double speed;
    if (axis == Axis.horizontal) {
      out =
          _drag.value * _toward > ScreenshotPreviewMotion.sideDistance ||
          velocity.dx * _toward > ScreenshotPreviewMotion.sideVelocity;
      target = _toward > 0
          ? widget.output.width - layout.card.left + 8
          : -(layout.card.right + 8);
      speed = velocity.dx;
    } else {
      out =
          _drag.value > ScreenshotPreviewMotion.downDistance ||
          velocity.dy > ScreenshotPreviewMotion.downVelocity;
      target = widget.output.height - layout.card.top + 8;
      speed = velocity.dy;
    }
    if (out) {
      _swipedOut = true;
      _run(ScreenshotPreviewMotion.slideOut, target, speed, widget.onSwiped);
    } else {
      _run(ScreenshotPreviewMotion.settle, 0, speed, () {
        _axis = null;
        if (!_pressed && !_hovered) widget.onRelease();
      });
    }
  }

  void _run(
    SpringDescription spring,
    double target,
    double velocity,
    VoidCallback done,
  ) {
    if (_reduced) {
      _drag.value = target;
      done();
      return;
    }
    _drag
        .animateWith(SpringSimulation(spring, _drag.value, target, velocity))
        .whenCompleteOrCancel(() {
          if (mounted) done();
        });
  }

  @override
  void dispose() {
    _enter.dispose();
    _leave.dispose();
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final card = layout.card;
    final radius = context.shellTheme.scaledRadius(
      ScreenshotPreviewMetrics.thumbnailRadius,
    );
    final from = widget.from.shift(-card.topLeft);
    return AnimatedBuilder(
      animation: Listenable.merge([_enter, _leave]),
      builder: (context, _) {
        final flight = ScreenshotPreviewMotion.enterCurve.transform(
          _enter.value,
        );
        final slides = widget.slides;
        // A sliding card comes in whole: nothing follows the thumbnail.
        final body = slides
            ? flight
            : ScreenshotPreviewMotion.body.transform(_enter.value);
        final leave = _leave.value;
        final away =
            _toward *
            (card.width + ScreenshotPreviewMetrics.phoneMargin) *
            (leave + (slides ? 1 - flight : 0));
        // The glass fades with the surface; an opacity group around it
        // would leave its blur nothing to blur.
        return Transform.translate(
          offset: _offset + Offset(away, 0),
          child: MouseRegion(
            onEnter: (_) => _hover(true),
            onExit: (_) => _hover(false),
            child: Listener(
              onPointerDown: (_) => _down(),
              onPointerUp: (_) => _up(),
              onPointerCancel: (_) => _up(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: _panStart,
                onPanUpdate: _panUpdate,
                onPanEnd: _panEnd,
                child: SizedBox.fromSize(
                  size: card.size,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: ScreenshotPreviewSurface(
                          mobile: widget.mobile,
                          fade: _surfaceFade,
                        ),
                      ),
                      for (final (rect, part) in widget.parts)
                        Positioned.fromRect(
                          rect: rect,
                          child: Opacity(
                            opacity: body * (1 - leave),
                            child: Transform.translate(
                              offset: Offset(
                                slides
                                    ? 0
                                    : -ScreenshotPreviewMotion.actionsTravel *
                                          (1 - body),
                                0,
                              ),
                              child: part,
                            ),
                          ),
                        ),
                      Positioned.fromRect(
                        rect: slides
                            ? layout.thumbnailSlot
                            : Rect.lerp(from, layout.thumbnailSlot, flight)!,
                        child: Opacity(
                          opacity: (slides ? flight : 1) * (1 - leave),
                          child: _thumbnail(
                            context,
                            slides ? radius : radius * flight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _thumbnail(BuildContext context, double radius) {
    final details = widget.capture.privateDetails;
    final proposed = details != null && !details.hidden;
    final thumbnail = ScreenshotPreviewThumbnail(
      // The finds drawn as the pixelation Hide writes, outlined.
      bytes: proposed
          ? details.preview ?? widget.capture.bytes
          : widget.capture.bytes,
      marks: proposed ? details.check.unitBoxes : const [],
      fillMarks: proposed && details.preview == null,
      thumbnail: widget.layout.thumbnail,
      radius: radius,
      widest: widget.slides
          ? widget.layout.thumbnailSlot.width
          : math.max(widget.from.width, widget.layout.thumbnailSlot.width),
      pixelWidth: widget.capture.pixelSize.width,
      length: widget.capture.length,
    );
    final onEdit = widget.onEdit;
    if (onEdit == null) return thumbnail;
    return Semantics(
      button: true,
      label: switch (widget.capture.kind) {
        CaptureKind.screenshot => context.l10n.screenshotPreviewEditThumbnail,
        CaptureKind.recording => context.l10n.recordingPreviewEditThumbnail,
      },
      excludeSemantics: true,
      child: GestureDetector(onTap: onEdit, child: thumbnail),
    );
  }
}

/// [entrance]'s share of [first], faded out by [next].
class _SurfaceFade extends CompoundAnimation<double> {
  _SurfaceFade({
    required super.first,
    required super.next,
    required this.entrance,
  });

  final Curve entrance;

  @override
  double get value => entrance.transform(first.value) * (1 - next.value);
}

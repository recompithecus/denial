part of 'app_deck_layer.dart';

/// One app as the deck poses it. In recents it is a card: a tap opens it,
/// and a swipe up throws it away.
class _DeckCard extends StatefulWidget {
  const _DeckCard({
    super.key,
    required this.window,
    required this.split,
    required this.onMenu,
    required this.over,
    required this.pose,
    required this.labelWidth,
    required this.labelOpacity,
    required this.onOpen,
    required this.onLeaving,
    required this.onDismissed,
    this.onMoveToDesk,
  });

  final DenialWindow window;
  final SplitWindows? split;
  final VoidCallback? onMenu;

  /// Windows opened over the app, such as its dialog, drawn over it.
  final List<DenialWindow> over;
  final ValueListenable<WindowPose> pose;
  final double labelWidth;

  /// The app's icon and name above the card; none without it.
  final Animation<double>? labelOpacity;
  final ValueChanged<DenialWindow> onOpen;

  /// The card was thrown away: the row may close over it at once.
  final ValueChanged<DenialWindow> onLeaving;

  /// The thrown card has left the screen: its app closes.
  final ValueChanged<DenialWindow> onDismissed;
  final ValueChanged<DenialWindow>? onMoveToDesk;

  @override
  State<_DeckCard> createState() => _DeckCardState();
}

class _DeckCardState extends State<_DeckCard>
    with SingleTickerProviderStateMixin {
  // Android 16 TaskViewDismissTouchController: half the off-screen travel,
  // 25dp undershoot, and BaseSwipeDetector's 1dp/ms release threshold.
  static const double _downwardRubberBandLimit = 25.0;
  static const double _dismissDistanceRatio = 0.5;
  static const double _dismissFlingVelocity = 1000.0;
  static const double _offscreenMargin = 16.0;

  /// A card swiped away shrinks as it leaves.
  static const double _dismissShrink = 0.1;

  /// How far the card is thrown up, in logical pixels, negative upward.
  late final motor.SingleMotionController _throw;
  late final _CardPose _pose;
  double _drag = 0;
  double _exit = -double.maxFinite;
  bool _leaving = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _throw = motor.SingleMotionController(
      motion: ShellSprings.cardReturn,
      vsync: this,
      initialValue: 0,
    )..addListener(_checkGone);
    _pose = _CardPose(widget.pose, _throw);
  }

  @override
  void didUpdateWidget(covariant _DeckCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pose != oldWidget.pose) _pose.base = widget.pose;
  }

  @override
  void dispose() {
    if (_leaving && !_dismissed) {
      // Taken off screen before it got out: the row has closed over it, so
      // its app still closes.
      final (close, window) = (widget.onDismissed, widget.window);
      WidgetsBinding.instance.addPostFrameCallback((_) => close(window));
    }
    _pose.dispose();
    _throw.dispose();
    super.dispose();
  }

  void _startDrag(DragStartDetails details) {
    if (_leaving) return;
    _throw.stop(canceled: true);
    _pose.length = math.max(
      1.0,
      _pose.base.value.rect.bottom + _offscreenMargin,
    );
    final value = _throw.value;
    final length = _pose.length;
    // Continue from where the card is, also inside its downward stretch.
    _drag = value <= 0
        ? value
        : length *
              (1 -
                  math.sqrt(
                    1 - (value / _downwardRubberBandLimit).clamp(0.0, 1.0),
                  ));
  }

  void _moveDrag(DragUpdateDetails details) {
    if (_leaving) return;
    _drag += details.delta.dy;
    final length = _pose.length;
    if (_drag <= 0) {
      _throw.value = _drag.clamp(-length, 0.0);
    } else {
      // Resistance unwinds smoothly when the finger reverses.
      final fraction = (_drag / length).clamp(0.0, 1.0);
      _throw.value =
          _downwardRubberBandLimit * Curves.decelerate.transform(fraction);
    }
  }

  void _endDrag(DragEndDetails details) {
    if (_leaving) return;
    final velocity = details.velocity.pixelsPerSecond.dy.clamp(-8000.0, 8000.0);
    final passed = _throw.value < -_pose.length * _dismissDistanceRatio;
    final flingUp = velocity < -_dismissFlingVelocity;
    final flingDown = velocity > _dismissFlingVelocity;
    // The release's direction comes before distance: thrown back down, a
    // card returns even past the threshold.
    if (flingUp || (passed && !flingDown)) {
      _leaving = true;
      _exit = -_pose.length;
      _throw
        ..motion = ShellSprings.cardDismiss
        ..animateTo(_exit, withVelocity: velocity);
      widget.onLeaving(widget.window);
    } else {
      _settleBack(velocity);
    }
  }

  void _settleBack([double velocity = 0]) {
    if (_leaving) return;
    _throw
      ..motion = ShellSprings.cardReturn
      ..animateTo(0, withVelocity: velocity);
  }

  /// The app closes as soon as its card has left the screen; the spring's
  /// tail past that would only delay it.
  void _checkGone() {
    if (!_leaving || _dismissed || _throw.value > _exit + _offscreenMargin) {
      return;
    }
    _dismissed = true;
    final window = widget.window;
    // Present this last frame before releasing the app's surface.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _throw.stop(canceled: true);
      widget.onDismissed(window);
    });
  }

  @override
  Widget build(BuildContext context) {
    final labelOpacity = widget.labelOpacity;
    final onMoveToDesk = widget.onMoveToDesk;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: WindowBackdropMotion(
            motion: _pose,
            child: PosedWindow(
              pose: _pose,
              child: widget.split != null
                  ? PhoneSplitStage(windows: widget.split!)
                  : widget.over.isEmpty
                  ? WindowSurface(
                      window: widget.window,
                      contentPadding: const EdgeInsets.only(
                        top: ReferenceShellMetrics.statusBarHeight,
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final window in [widget.window, ...widget.over])
                          WindowSurface(
                            key: ValueKey<int>(window.objectId),
                            window: window,
                            // Glass would hide the app beneath.
                            applyBackdrop: window == widget.window,
                            contentPadding: const EdgeInsets.only(
                              top: ReferenceShellMetrics.statusBarHeight,
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
        if (labelOpacity != null)
          Positioned(
            left: 0,
            top: 0,
            width: widget.labelWidth,
            height: OverviewCardLabel.height,
            child: IgnorePointer(
              child: CompositedTranslation(
                translation: _pose.label,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                child: FadeTransition(
                  opacity: labelOpacity,
                  child: OverviewCardLabel(
                    window: widget.window,
                    trailingSpace: onMoveToDesk == null
                        ? 0
                        : _MoveToDeskButton.size + OverviewCardLabel.gap,
                  ),
                ),
              ),
            ),
          ),
        _PoseHitRegion(
          pose: _pose,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!_leaving) widget.onOpen(widget.window);
            },
            onVerticalDragStart: _startDrag,
            onVerticalDragUpdate: _moveDrag,
            onVerticalDragEnd: _endDrag,
            onVerticalDragCancel: _settleBack,
          ),
        ),
        if (widget.onMenu != null)
          Positioned.fill(
            child: CompositedTranslation(
              translation: _pose.label,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              child: Align(
                alignment: Alignment.topLeft,
                child: Semantics(
                  label: 'App menu',
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onMenu,
                    child: const SizedBox.square(
                      dimension: OverviewCardLabel.iconSize,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (labelOpacity != null && onMoveToDesk != null)
          // The translation spans the deck, so a tap on the button is tested
          // where the label is drawn, not at the label's untranslated slot.
          Positioned.fill(
            child: CompositedTranslation(
              translation: _pose.label,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    width: widget.labelWidth,
                    height: OverviewCardLabel.height,
                    child: FadeTransition(
                      opacity: labelOpacity,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _MoveToDeskButton(
                          onTap: () {
                            if (!_leaving) onMoveToDesk(widget.window);
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The deck's pose of a card, thrown up and shrinking as it leaves.
class _CardPose extends ChangeNotifier implements ValueListenable<WindowPose> {
  _CardPose(this._base, this._throw) {
    _base.addListener(_changed);
    _throw.addListener(_changed);
    _changed();
  }

  ValueListenable<WindowPose> _base;
  final Animation<double> _throw;

  /// How far the card travels to leave the screen.
  double length = 1;

  /// Where the card's label goes: above its top edge.
  final label = ValueNotifier(Offset.zero);

  ValueListenable<WindowPose> get base => _base;
  set base(ValueListenable<WindowPose> value) {
    if (identical(value, _base)) return;
    _base.removeListener(_changed);
    _base = value..addListener(_changed);
    _changed();
  }

  @override
  WindowPose get value {
    final pose = _base.value;
    final dy = _throw.value;
    if (dy == 0) return pose;
    final shrink =
        1 - _DeckCardState._dismissShrink * (-dy / length).clamp(0.0, 1.0);
    final rect = pose.rect;
    return WindowPose(
      Rect.fromCenter(
        center: rect.center.translate(0, dy),
        width: rect.width * shrink,
        height: rect.height * shrink,
      ),
      pose.radius * shrink,
      opacity: pose.opacity,
    );
  }

  void _changed() {
    final rect = value.rect;
    label.value = Offset(
      rect.left,
      rect.top - OverviewCardLabel.gap - OverviewCardLabel.height,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _base.removeListener(_changed);
    _throw.removeListener(_changed);
    label.dispose();
    super.dispose();
  }
}

/// Takes touches only inside its [pose], in the screen's coordinates.
class _PoseHitRegion extends SingleChildRenderObjectWidget {
  const _PoseHitRegion({required this.pose, super.child});

  final ValueListenable<WindowPose> pose;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPoseHitRegion(pose);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderPoseHitRegion).pose = pose;
  }
}

class _RenderPoseHitRegion extends RenderProxyBox {
  _RenderPoseHitRegion(this.pose);

  ValueListenable<WindowPose> pose;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final current = pose.value;
    if (current.opacity <= 0 ||
        !RRect.fromRectAndRadius(
          current.rect,
          Radius.circular(current.radius),
        ).contains(position)) {
      return false;
    }
    return super.hitTest(result, position: position);
  }
}

/// Places [RecentsStatsPanel] in the open band below the recents preview card.
class _RecentsStatsDockSlot extends StatelessWidget {
  const _RecentsStatsDockSlot({
    required this.geometry,
    required this.fullyOpen,
    required this.occluded,
  });

  final DeckGeometry geometry;
  final bool fullyOpen;
  final ValueListenable<bool>? occluded;

  @override
  Widget build(BuildContext context) {
    final landscape = geometry.size.width > geometry.size.height;
    final top = geometry.card.bottom + (landscape ? 6.0 : 8.0);
    final bottomInset = math.max(
      geometry.padding.bottom,
      landscape ? 18.0 : 24.0,
    );
    final availableHeight = math.max(
      0.0,
      geometry.size.height - top - bottomInset,
    );
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      bottom: bottomInset,
      child: ValueListenableBuilder<bool>(
        valueListenable: occluded ?? const AlwaysStoppedAnimation<bool>(false),
        builder: (context, hiddenByShade, _) => RecentsStatsPanel(
          active: fullyOpen && !hiddenByShade,
          availableWidth: geometry.size.width,
          availableHeight: availableHeight,
        ),
      ),
    );
  }
}

/// Sends a card's app to the monitor beside the phone.
class _MoveToDeskButton extends StatelessWidget {
  const _MoveToDeskButton({required this.onTap});

  static const double size = 40;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = ShellTheme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF5F5F7) : const Color(0xFF1C1C1E);
    return Semantics(
      button: true,
      label: context.l10n.moveToMonitor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? const Color(0x73000000) : const Color(0x8CFFFFFF),
            border: Border.all(
              color: dark ? const Color(0x24FFFFFF) : const Color(0x1F000000),
            ),
          ),
          child: Icon(Icons.desktop_windows_rounded, size: 20, color: ink),
        ),
      ),
    );
  }
}

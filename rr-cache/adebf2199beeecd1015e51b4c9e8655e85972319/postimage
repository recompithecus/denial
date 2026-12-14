import 'package:denial_desktop/src/state/immersive_gesture_bar.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/rendering.dart' show CompositedTranslation;
import 'package:denial_flutter_sdk/shell_theme.dart' show liquidMotionReducedOf;
import 'package:denial_flutter_sdk/system_services.dart'
    show hapticsServiceProvider;

import '../features/setup/first_user_account.dart' show firstUserHelperProvider;
import 'burn_in_shift.dart';
import 'gesture_hint.dart';
import 'liquid_pill.dart';
import 'lock/lock_screen_layer.dart' show userVerificationVisibleProvider;
import 'shade/shade_progress.dart'
    show shadeProgressProvider, shadeSheetProvider;
import 'system_bar_slide.dart';

/// The home pill at the bottom of the screen. An upward pull arms recents,
/// with a tap of the haptic motor, and opens it on release; a fast flick
/// sends an app home or opens recents from home. A downward swipe
/// closes recents, and a horizontal swipe moves the row of apps, whose
/// release sends it to the adjacent app or back. A swipe that starts while
/// the apps still move takes them from where they are: sideways it holds
/// the row, upward it lifts the app in front as the row settles.
///
/// Over a full-screen app the pill steps aside, and a swipe up from the
/// bottom edge only brings it back for a while ([immersiveGestureBarProvider]).
class BottomGestureHandle extends ConsumerStatefulWidget {
  const BottomGestureHandle({super.key});

  @override
  ConsumerState<BottomGestureHandle> createState() =>
      _BottomGestureHandleState();
}

class _BottomGestureHandleState extends ConsumerState<BottomGestureHandle>
    with SingleTickerProviderStateMixin {
  static const double _closeDistance = 72.0;
  static const double _switchDistance = 82.0;
  static const double _flickVelocity = 650.0;
  static const double _switchFlickVelocity = 720.0;
  static const double _axisLockRatio = 1.18;

  /// A faster upward fling sends an app home or opens recents from home. A
  /// slower pull arms recents after [_recentsArmFraction] of the screen and
  /// stays armed until it comes back below [_recentsDisarmFraction], so a
  /// finger resting at the threshold does not flicker it.
  static const double _homeFlickVelocity = 1100.0;
  static const double _recentsArmFraction = 0.06;
  static const double _recentsDisarmFraction = 0.045;

  /// Minimum finger travel on the pill that counts as a gesture and closes
  /// an open keyboard, even before the pan recognizer crosses its slop.
  static const double _keyboardDismissDistance = 8.0;

  // The pill follows the drag without rebuilding: its lift moves a retained
  // layer, and only a change of [_armed] rebuilds it.
  late final ValueListenable<Offset> _drag;
  final _lift = ValueNotifier(Offset.zero);
  final _armed = ValueNotifier(false);

  /// How the pill looks: liquid that follows the finger. It never decides
  /// anything about the gesture.
  late final PillLiquid _liquid = PillLiquid(this);
  bool _overviewVisible = false;
  bool _hasSwitchTarget = false;
  double _recentsArmTravel = double.infinity;
  double _recentsDisarmTravel = double.infinity;
  bool _recentsArmed = false;

  // Keep an independent velocity estimate for compositor-generated pointer
  // streams, where event coalescing can otherwise under-report a short flick.
  final Stopwatch _panClock = Stopwatch();
  VelocityTracker _panVelocity = VelocityTracker.withKind(
    PointerDeviceKind.touch,
  );
  Offset _panTravel = Offset.zero;
  int? _pointerDownId;
  Offset _pointerDownPosition = Offset.zero;
  bool _pointerDismissedKeyboard = false;

  @override
  void initState() {
    super.initState();
    _drag = ref.read(referenceShellProvider.notifier).gestureDrag
      ..addListener(_dragged);
    ref.read(hapticsServiceProvider).prewarm();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _liquid.reduced = liquidMotionReducedOf(context);
  }

  @override
  void dispose() {
    _liquid.dispose();
    _drag.removeListener(_dragged);
    _lift.dispose();
    _armed.dispose();
    super.dispose();
  }

  void _dragged() {
    final armed = _recentsArmed;
    _syncPill();
    if (_recentsArmed != armed) {
      ref.read(referenceShellProvider.notifier).armRecents(_recentsArmed);
    }
  }

  void _syncPill() {
    final drag = _drag.value;
    final lift = (-drag.dy / ReferenceShellMetrics.gesturePillLiftTravel).clamp(
      0.0,
      1.0,
    );
    _lift.value = Offset(0, -lift * 8.0);
    final up = -drag.dy;
    final recents =
        !_overviewVisible &&
        up > (_recentsArmed ? _recentsDisarmTravel : _recentsArmTravel);
    if (recents != _recentsArmed) {
      _recentsArmed = recents;
      if (recents) ref.read(hapticsServiceProvider).pulse();
    }
    _armed.value = _overviewVisible
        ? drag.dy > _closeDistance
        : recents || _horizontalSwitchArmed(drag, hasTarget: _hasSwitchTarget);
    final progress = _overviewVisible
        ? drag.dy / _closeDistance
        : [
            up / _recentsArmTravel,
            if (_hasSwitchTarget) drag.dx.abs() / _switchDistance,
          ].reduce((a, b) => a > b ? a : b);
    _liquid.arm(progress, armed: _armed.value);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      referenceShellProvider.select(
        (state) =>
            state.quickSettingsVisible ||
            state.lockLayerVisible ||
            state.systemOverlay != null,
      ),
      (_, hidden) {
        if (hidden) _liquid.settleNow();
      },
    );
    ref.listen<bool>(userVerificationVisibleProvider, (_, visible) {
      if (visible) _liquid.settleNow();
    });
    final shell = ref.watch(
      referenceShellProvider.select(
        (state) => (
          overviewVisible: state.overviewVisible,
          hasSwitchTarget: state.canSwitchApps,
          keyboardOpen: state.edgePanelEngaged,
          quickSettingsActive:
              state.quickSettingsEngaged || state.quickSettingsDragActive,
          covered: state.lockLayerVisible || state.systemOverlay != null,
        ),
      ),
    );
    final covered =
        shell.covered ||
        ref.watch(firstUserHelperProvider) != null ||
        ref.watch(userVerificationVisibleProvider);
    if (covered) {
      _pointerDownId = null;
      _pointerDismissedKeyboard = false;
      return const SizedBox.shrink();
    }
    _overviewVisible = shell.overviewVisible;
    _hasSwitchTarget = shell.hasSwitchTarget;
    final size = MediaQuery.sizeOf(context);
    _recentsArmTravel = size.height * _recentsArmFraction;
    _recentsDisarmTravel = size.height * _recentsDisarmFraction;
    _syncPill();
    final controller = ref.read(referenceShellProvider.notifier);
    final shadeProgress = ref.watch(shadeProgressProvider);
    final sheet = ref.watch(shadeSheetProvider);
    final hitHeight = shell.keyboardOpen
        ? ReferenceShellMetrics.gestureKeyboardHitHeight
        : ReferenceShellMetrics.gestureHitHeight;
    final immersive = ref.read(immersiveGestureBarProvider.notifier);
    final bar = ref.watch(immersiveGestureBarProvider);
    final hidden = bar == ImmersiveGestureBar.hidden;

    return Positioned(
      left: 0,
      right: 0,
      bottom: ReferenceShellMetrics.gestureBottomInset,
      child: AnimatedBuilder(
        animation: shadeProgress,
        builder: (context, child) {
          final progress = shadeProgress.value;
          final opacity = progress <= 0.0
              ? 1.0
              : sheet
              ? (1.0 - ((progress - 0.90) / 0.08).clamp(0.0, 1.0))
              : (1.0 - (progress * 3.0).clamp(0.0, 1.0));
          if (opacity <= 0.0) {
            return const SizedBox.shrink();
          }
          final painted = opacity >= 1.0
              ? child!
              : Opacity(opacity: opacity, child: child);
          final shaded = shell.quickSettingsActive || progress > 0.05;
          return Stack(
            alignment: Alignment.bottomCenter,
            children: [
              IgnorePointer(ignoring: shaded || hidden, child: painted),
              if (hidden && !shaded) _RevealStrip(onReveal: immersive.reveal),
            ],
          );
        },
        child: Center(
          child: RepaintBoundary(
            child: Listener(
              onPointerDown: _pointerDown,
              onPointerMove: (event) => _pointerMove(controller, event),
              onPointerUp: (event) => _pointerUp(controller, event),
              onPointerCancel: _pointerCancel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => _handlePanStart(controller),
                onPanUpdate: (details) => _handlePanUpdate(controller, details),
                onPanCancel: () {
                  controller.resetGestureDrag();
                  _liquid.release(PillRelease.settle);
                },
                onPanEnd: (details) => _handlePanEnd(controller, details),
                child: SizedBox(
                  width: ReferenceShellMetrics.gestureHitWidth,
                  height: hitHeight,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        bottom:
                            ReferenceShellMetrics.gesturePillCentre -
                            ReferenceShellMetrics.gestureBottomInset -
                            PillLiquid.restThickness / 2,
                      ),
                      child: SystemBarSlide(
                        hidden: hidden,
                        away: ReferenceShellMetrics.immersivePillAway,
                        animate: !_liquid.reduced,
                        // A pill a swipe revealed shows with gesture hints
                        // off too: showing it is what the swipe is for.
                        builder: (context, gone) => gone
                            ? const SizedBox.shrink()
                            : bar == ImmersiveGestureBar.revealed
                            ? _pill()
                            : GestureHint(child: _pill()),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The pill as drawn: liquid that follows the finger, shifted against
  /// burn-in.
  Widget _pill() => BurnInShift(
    child: CompositedTranslation(
      translation: _lift,
      child: LiquidPill(liquid: _liquid),
    ),
  );

  void _pointerDown(PointerDownEvent event) {
    if (_pointerDownId == null) {
      _pointerDownId = event.pointer;
      _pointerDownPosition = event.position;
      _pointerDismissedKeyboard = false;
      ref.read(immersiveGestureBarProvider.notifier).hold();
    }
    _liquid.touch(
      event.localPosition.dx - ReferenceShellMetrics.gestureHitWidth / 2,
    );
  }

  void _pointerMove(
    ReferenceShellController controller,
    PointerMoveEvent event,
  ) {
    if (event.pointer == _pointerDownId &&
        !_pointerDismissedKeyboard &&
        (event.position - _pointerDownPosition).distance >=
            _keyboardDismissDistance) {
      _pointerDismissedKeyboard = true;
      controller.dismissEdgePanel();
    }
  }

  /// A tap, or a swipe the pan has not settled yet.
  void _pointerUp(ReferenceShellController controller, PointerUpEvent event) {
    if (event.pointer == _pointerDownId) {
      if (!_pointerDismissedKeyboard &&
          (event.position - _pointerDownPosition).distance >=
              _keyboardDismissDistance) {
        controller.dismissEdgePanel();
      }
      _pointerDownId = null;
      _pointerDismissedKeyboard = false;
      ref.read(immersiveGestureBarProvider.notifier).release();
    }
    _liquid.release(PillRelease.settle);
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer == _pointerDownId) {
      _pointerDownId = null;
      _pointerDismissedKeyboard = false;
      ref.read(immersiveGestureBarProvider.notifier).release();
    }
    _liquid.release(PillRelease.settle);
  }

  void _handlePanStart(ReferenceShellController controller) {
    _pointerDismissedKeyboard = true;
    controller.dismissEdgePanel();
    _beginPanTracking();
    controller.resetGestureDrag();
  }

  void _handlePanUpdate(
    ReferenceShellController controller,
    DragUpdateDetails details,
  ) {
    _trackPan(details.delta);
    controller.updateGestureDrag(details.delta);
    _liquid.drag(_panTravel, _panVelocity.getVelocity().pixelsPerSecond.dx);
  }

  void _handlePanEnd(
    ReferenceShellController controller,
    DragEndDetails details,
  ) {
    _panClock.stop();
    // Raw travel (not the axis-locked visual drag, which is zeroed for short
    // gestures) and the stronger of our / Flutter's velocity estimate.
    final drag = _panTravel;
    final velocity = _strongerVelocity(
      _panVelocity.getVelocity().pixelsPerSecond,
      details.velocity.pixelsPerSecond,
    );
    final acted = _resolvePan(controller, drag, velocity);
    _liquid.release(
      acted ? PillRelease.launch : PillRelease.settle,
      velocity: velocity,
    );
  }

  /// Whether the swipe did something: closed recents, moved the row, went
  /// home or opened recents.
  bool _resolvePan(
    ReferenceShellController controller,
    Offset drag,
    Offset velocity,
  ) {
    final currentState = ref.read(referenceShellProvider);

    if (currentState.overviewVisible) {
      if (drag.dy > _closeDistance || velocity.dy > _flickVelocity) {
        controller.closeOverview();
        return true;
      }
      controller.resetGestureDrag(releaseVelocity: velocity.dy);
      return false;
    }

    if (controller.holdsRow || _horizontalFlick(currentState, drag, velocity)) {
      controller.releaseRow(velocity.dx);
      return drag.dx.abs() > _switchDistance ||
          velocity.dx.abs() > _switchFlickVelocity;
    }

    // A fast up-flick sends an app home or opens recents when already home.
    // A longer pull also opens recents; smaller gestures cancel.
    final hasForeground = currentState.foregroundWindow != null;
    final armed = _recentsArmed || -drag.dy > _recentsArmTravel;
    if (currentState.launchTransitionActive) {
      if (velocity.dy < -_homeFlickVelocity || armed) {
        controller.goHome(releaseVelocity: velocity.dy);
        return true;
      }
      controller.resetGestureDrag(releaseVelocity: velocity.dy);
      return false;
    }
    if (velocity.dy < -_homeFlickVelocity) {
      if (hasForeground) {
        controller.goHome(releaseVelocity: velocity.dy);
      } else {
        controller.openOverview(releaseVelocity: velocity.dy);
      }
      return true;
    } else if (armed) {
      controller.openOverview(releaseVelocity: velocity.dy);
      return true;
    }
    controller.resetGestureDrag(releaseVelocity: velocity.dy);
    return false;
  }

  void _beginPanTracking() {
    _panTravel = Offset.zero;
    _panVelocity = VelocityTracker.withKind(PointerDeviceKind.touch);
    _panClock
      ..reset()
      ..start();
    _panVelocity.addPosition(Duration.zero, _panTravel);
  }

  void _trackPan(Offset delta) {
    _panTravel += delta;
    _panVelocity.addPosition(_panClock.elapsed, _panTravel);
  }

  /// Per-axis, keeps whichever source reports the larger magnitude, so a usable
  /// fling survives even if one estimator under-reports.
  Offset _strongerVelocity(Offset a, Offset b) {
    return Offset(
      a.dx.abs() >= b.dx.abs() ? a.dx : b.dx,
      a.dy.abs() >= b.dy.abs() ? a.dy : b.dy,
    );
  }

  bool _horizontalSwitchArmed(Offset drag, {required bool hasTarget}) {
    if (!hasTarget) {
      return false;
    }
    return drag.dx.abs() > _switchDistance &&
        drag.dx.abs() > drag.dy.abs() * _axisLockRatio;
  }

  /// A short sideways flick, too quick for the axis to lock, still switches.
  bool _horizontalFlick(
    ReferenceShellState state,
    Offset drag,
    Offset velocity,
  ) {
    if (state.launchTransitionActive ||
        velocity.dx.abs() <= _switchFlickVelocity) {
      return false;
    }
    return drag.dx.abs() > drag.dy.abs() * _axisLockRatio ||
        velocity.dx.abs() > velocity.dy.abs() * _axisLockRatio;
  }
}

/// Over a full-screen app, the strip along the bottom edge where the hidden
/// pill was. The compositor hands it a swipe up from the edge
/// ([ReferenceShellMetrics.immersiveRevealRect]); the swipe only reveals the
/// pill, so it never goes home, opens recents or switches apps.
class _RevealStrip extends StatelessWidget {
  const _RevealStrip({required this.onReveal});

  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height:
          ReferenceShellMetrics.immersiveRevealHeight -
          ReferenceShellMetrics.gestureBottomInset,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) {
          if (details.delta.dy < 0) onReveal();
        },
      ),
    );
  }
}

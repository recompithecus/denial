import 'package:denial_flutter_sdk/motion.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/osk_split.dart';
import '../../state/reference_shell_controller.dart';
import '../../state/reference_shell_metrics.dart';

/// The keyboard as the drawer sees it: whether it is up, and what sets its
/// height ([ReferenceShellMetrics.edgePanelHeight]).
typedef HomeDrawerKeyboard = ({bool up, bool shortcuts, bool split});

final homeDrawerKeyboardProvider = Provider.autoDispose<HomeDrawerKeyboard>((
  ref,
) {
  final (up, shortcuts) = ref.watch(
    referenceShellProvider.select(
      (state) => (state.edgePanelVisible, state.oskShortcuts),
    ),
  );
  return (up: up, shortcuts: shortcuts, split: ref.watch(oskSplitProvider));
});

/// How far the keyboard has risen, 0 to 1, as the edge panel draws it: the
/// same spring from the same moment ([Motion.gentle], as `EdgePanelLayer`
/// settles), and the finger's travel while the panel is dragged. The
/// drawer's field rides on it, so the field and the keyboard move as one.
class HomeDrawerKeyboardRise {
  HomeDrawerKeyboardRise({
    required TickerProvider vsync,
    required this._drag,
    required bool up,
  }) : _up = up,
       controller = AnimationController.unbounded(
         vsync: vsync,
         value: up ? 1.0 : 0.0,
       ) {
    _drag.addListener(_followDrag);
  }

  final ValueListenable<double> _drag;

  /// The rise; listen to it to move with the keyboard.
  final AnimationController controller;

  bool _up;

  /// The rise, kept between 0 and 1 (the spring may pass its end a little).
  double get value => controller.value.clamp(0.0, 1.0).toDouble();

  void _followDrag() {
    if (_up || controller.isAnimating) return;
    controller.value = _drag.value;
  }

  /// The keyboard is [up] now; [instant] when animations are off.
  void settle({required bool up, required bool instant}) {
    if (up == _up && !controller.isAnimating) return;
    _up = up;
    if (instant) {
      controller.value = up ? 1.0 : 0.0;
      return;
    }
    springTo(
      controller,
      up ? 1.0 : 0.0,
      spring: Motion.gentle,
      telemetryLabel: 'home_drawer_keyboard',
    );
  }

  void dispose() {
    _drag.removeListener(_followDrag);
    controller.dispose();
  }
}

/// The keyboard's height for a drawer of [size].
double homeDrawerKeyboardHeight(Size size, HomeDrawerKeyboard keyboard) =>
    ReferenceShellMetrics.edgePanelHeight(
      size,
      shortcuts: keyboard.shortcuts,
      split: keyboard.split,
    );

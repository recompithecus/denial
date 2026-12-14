import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'reference_shell_controller.dart';

/// The home pill over a full-screen app (`ReferenceShellState.immersive`).
enum ImmersiveGestureBar {
  /// No full-screen app is in front: the pill is where it always is.
  off,

  /// The pill and the keyboard's pill beside it are out of sight, and the
  /// app takes the touches where they were. A swipe up from the bottom edge
  /// only reveals them.
  hidden,

  /// A swipe up from the bottom edge brought the pills back. They act as
  /// usual until they hide again.
  revealed,
}

/// Android's immersive mode with transient bars
/// (`BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE`) for the home pill: the first
/// swipe up from the bottom edge only reveals the pill, a second swipe on
/// it goes home, opens recents or switches apps, and the pill hides again
/// after [timeout]. A finger on the pill holds it, and lifting the finger
/// starts the timeout again.
final immersiveGestureBarProvider =
    NotifierProvider<ImmersiveGestureBarController, ImmersiveGestureBar>(
      ImmersiveGestureBarController.new,
    );

class ImmersiveGestureBarController extends Notifier<ImmersiveGestureBar> {
  /// How long revealed bars stay: SystemUI's AutoHideController
  /// (`AUTO_HIDE_TIMEOUT_MS`).
  static const timeout = Duration(milliseconds: 2250);

  Timer? _hide;

  @override
  ImmersiveGestureBar build() {
    // A full-screen app coming to the front, or leaving it, starts over.
    final immersive = ref.watch(
      referenceShellProvider.select((state) => state.immersive),
    );
    ref.onDispose(() => _hide?.cancel());
    return immersive ? ImmersiveGestureBar.hidden : ImmersiveGestureBar.off;
  }

  /// A swipe up from the bottom edge, while the pills are hidden.
  void reveal() {
    if (state != ImmersiveGestureBar.hidden) return;
    state = ImmersiveGestureBar.revealed;
    _schedule();
  }

  /// A finger went down on a revealed pill: it stays while the finger does.
  void hold() {
    if (state == ImmersiveGestureBar.revealed) _hide?.cancel();
  }

  /// The finger left the pill without taking the app away.
  void release() {
    if (state == ImmersiveGestureBar.revealed) _schedule();
  }

  void _schedule() {
    _hide?.cancel();
    _hide = Timer(timeout, () {
      if (state == ImmersiveGestureBar.revealed) {
        state = ImmersiveGestureBar.hidden;
      }
    });
  }
}

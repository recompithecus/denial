import 'dart:async';

import 'package:flutter/foundation.dart';

/// Whether a control is pressed, shown for at least [minimum] however short
/// the tap, so a quick tap still shows its press.
class ShellPressState extends ValueNotifier<bool> {
  ShellPressState({this.minimum = const Duration(milliseconds: 90)})
    : super(false);

  /// The least time a press shows.
  Duration minimum;

  final Stopwatch _held = Stopwatch();
  Timer? _release;

  /// A finger or button went down on the control.
  void down() {
    _release?.cancel();
    _held
      ..reset()
      ..start();
    value = true;
  }

  /// It lifted, or the press was cancelled.
  void up() {
    final left = minimum - _held.elapsed;
    if (left <= Duration.zero) {
      value = false;
      return;
    }
    _release?.cancel();
    _release = Timer(left, () => value = false);
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }
}

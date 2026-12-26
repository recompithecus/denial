import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// A theme's curves by role. One left null is Denial's: the curve each
/// animation of that role was tuned with, which are not all the same.
@immutable
class ShellCurveScale {
  const ShellCurveScale({
    this.standard,
    this.emphasized,
    this.decelerate,
    this.accelerate,
  });

  /// Denial's curves.
  static const ShellCurveScale denial = ShellCurveScale();

  /// Small changes of state: a lift, a tile turning on.
  final Cubic? standard;

  /// Moves that both leave and arrive.
  final Cubic? emphasized;

  /// Things that enter.
  final Cubic? decelerate;

  /// Things that leave for good.
  final Cubic? accelerate;
}

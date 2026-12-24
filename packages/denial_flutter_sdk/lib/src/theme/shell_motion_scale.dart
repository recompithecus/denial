import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import 'motion.dart';
import 'shell_curve_scale.dart';

/// A theme's motion: a few durations by role and one spring for controls.
/// [Motion] keeps the shell's choreography (overview, launch, recents);
/// these are for the small things a theme restyles.
///
/// A theme gives each duration as tuned; it is read as long as the user's
/// animation speed makes it ([Motion.scaled]), as [Motion]'s own are.
/// Denial's defaults are [Motion]'s tuned values.
@immutable
class ShellMotionScale {
  const ShellMotionScale({
    this._pressHold = const Duration(milliseconds: 90),
    this._microIn = const Duration(milliseconds: 90),
    this._microOut = const Duration(milliseconds: 90),
    this._quick = const Duration(milliseconds: 160),
    this._settle = const Duration(milliseconds: 220),
    this._structural = const Duration(milliseconds: 300),
    this.curves = ShellCurveScale.denial,
    this.spring = Motion.snappy,
    this.liquid = true,
  });

  final Duration _pressHold;
  final Duration _microIn;
  final Duration _microOut;
  final Duration _quick;
  final Duration _settle;
  final Duration _structural;

  /// Denial's motion.
  static const ShellMotionScale denial = ShellMotionScale();

  /// The durations as the theme gave them, before the user's animation
  /// speed.
  ({
    Duration pressHold,
    Duration microIn,
    Duration microOut,
    Duration quick,
    Duration settle,
    Duration structural,
  })
  get tuned => (
    pressHold: _pressHold,
    microIn: _microIn,
    microOut: _microOut,
    quick: _quick,
    settle: _settle,
    structural: _structural,
  );

  /// The longest a press, or what is joined to a key, shows after the finger
  /// lifts, whatever a theme gives.
  static const Duration longestEcho = Duration(seconds: 1);

  /// The least time a press shows, however short the tap.
  Duration get pressHold => Motion.scaled(_pressHold);

  /// Something joined to a finger appears in [microIn] and leaves in
  /// [microOut]: a key's balloon.
  Duration get microIn => Motion.scaled(_microIn);
  Duration get microOut => Motion.scaled(_microOut);

  /// Pointer transients and scrims.
  Duration get quick => Motion.scaled(_quick);

  /// Things that close or return.
  Duration get settle => Motion.scaled(_settle);

  /// Screen changes.
  Duration get structural => Motion.scaled(_structural);

  /// The curves by role, which [Motion]'s follow.
  final ShellCurveScale curves;

  /// Switches, segmented choices and a touch menu opening.
  final SpringDescription spring;

  /// Whether liquid effects (pours, beads, sloshing) belong to the theme.
  /// Off, they settle at once, as with the user's liquid animations off.
  final bool liquid;

  @override
  bool operator ==(Object other) =>
      other is ShellMotionScale &&
      other._pressHold == _pressHold &&
      other._microIn == _microIn &&
      other._microOut == _microOut &&
      other._quick == _quick &&
      other._settle == _settle &&
      other._structural == _structural &&
      identical(other.curves, curves) &&
      other.spring.mass == spring.mass &&
      other.spring.stiffness == spring.stiffness &&
      other.spring.damping == spring.damping &&
      other.liquid == liquid;

  @override
  int get hashCode => Object.hash(
    _pressHold,
    _microIn,
    _microOut,
    _quick,
    _settle,
    _structural,
    curves,
    spring.stiffness,
    spring.damping,
    liquid,
  );
}

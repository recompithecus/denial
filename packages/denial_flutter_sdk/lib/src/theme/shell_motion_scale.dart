import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import 'motion.dart';

/// A theme's motion: a few durations by role and one spring for controls.
/// [Motion] keeps the shell's choreography (overview, launch, recents);
/// these are for the small things a theme restyles.
@immutable
class ShellMotionScale {
  const ShellMotionScale({
    this.pressHold = Motion.pill,
    this.microIn = const Duration(milliseconds: 90),
    this.microOut = const Duration(milliseconds: 90),
    this.quick = Motion.tile,
    this.settle = Motion.cardSettle,
    this.structural = Motion.desktopPanelOpen,
    this.spring = Motion.snappy,
    this.liquid = true,
  });

  /// Denial's motion.
  static const ShellMotionScale denial = ShellMotionScale();

  /// The least time a press shows, however short the tap.
  final Duration pressHold;

  /// Something joined to a finger appears in [microIn] and leaves in
  /// [microOut]: a key's balloon.
  final Duration microIn;
  final Duration microOut;

  /// Pointer transients and scrims.
  final Duration quick;

  /// Things that close or return.
  final Duration settle;

  /// Screen changes.
  final Duration structural;

  /// Switches, segmented choices and a touch menu opening.
  final SpringDescription spring;

  /// Whether liquid effects (pours, beads, sloshing) belong to the theme.
  /// Off, they settle at once, as with the user's liquid animations off.
  final bool liquid;

  @override
  bool operator ==(Object other) =>
      other is ShellMotionScale &&
      other.pressHold == pressHold &&
      other.microIn == microIn &&
      other.microOut == microOut &&
      other.quick == quick &&
      other.settle == settle &&
      other.structural == structural &&
      other.spring.mass == spring.mass &&
      other.spring.stiffness == spring.stiffness &&
      other.spring.damping == spring.damping &&
      other.liquid == liquid;

  @override
  int get hashCode => Object.hash(
    pressHold,
    microIn,
    microOut,
    quick,
    settle,
    structural,
    spring.stiffness,
    spring.damping,
    liquid,
  );
}

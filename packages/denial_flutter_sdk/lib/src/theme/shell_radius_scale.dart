import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'shell_density.dart';
import 'tokens.dart';

/// A theme's corner radii before the user's roundness, and how a shape set
/// into another takes its radius from its container's.
@immutable
class ShellRadiusScale {
  const ShellRadiusScale({
    this.base = ShellRadii.chip,
    this.panel = ShellRadii.panel,
    this.notification = ShellRadii.notification,
    this.tile = ShellRadii.tile,
    this.tileWide = ShellRadii.tileWide,
    this.chip = ShellRadii.chip,
    this.roundButton = ShellRadii.roundButton,
    this.pointerShare = 1,
    this.nestedShare = 0.55,
  });

  /// Denial's radii, [ShellRadii].
  static const ShellRadiusScale denial = ShellRadiusScale();

  /// The radius of a floating surface or a group for touch, the one every
  /// other derives from.
  final double base;

  /// Windows and panels: peer top-level surfaces share one shape.
  final double panel;
  final double notification;
  final double tile;
  final double tileWide;
  final double chip;
  final double roundButton;

  /// The share of [base] that the same surfaces take at pointer size.
  final double pointerShare;

  /// The share of its container's radius a shape set into it takes.
  final double nestedShare;

  /// [base] for [density], before roundness.
  double baseFor(ShellDensity density) => switch (density) {
    ShellDensity.touch => base,
    ShellDensity.pointer => base * pointerShare,
  };

  /// The radius of a shape set into a container of radius [container].
  double nested(double container) => container * nestedShare;

  /// The radius of a highlight drawn [inset] in from a row whose corners
  /// are [container]: it follows the row's curve, and never drops below the
  /// nested radius.
  double highlight(double container, double inset) =>
      math.max(container - inset, nested(container));

  @override
  bool operator ==(Object other) =>
      other is ShellRadiusScale &&
      other.base == base &&
      other.panel == panel &&
      other.notification == notification &&
      other.tile == tile &&
      other.tileWide == tileWide &&
      other.chip == chip &&
      other.roundButton == roundButton &&
      other.pointerShare == pointerShare &&
      other.nestedShare == nestedShare;

  @override
  int get hashCode => Object.hash(
    base,
    panel,
    notification,
    tile,
    tileWide,
    chip,
    roundButton,
    pointerShare,
    nestedShare,
  );
}

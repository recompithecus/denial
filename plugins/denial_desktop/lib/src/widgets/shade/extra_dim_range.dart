import 'package:flutter/foundation.dart' show immutable;

/// The brightness slider with extra dim (`appearance.extraDim`): one value
/// from 0 to 1 for two controls. The top of the bar is the backlight, from
/// its lowest level to full. Below [boundary] the backlight stays at its
/// lowest and software dimming takes the picture from none down to
/// [dimmingFloor], the floor Settings' own dimming slider stops at.
abstract final class ExtraDimRange {
  /// Where the backlight's range ends: the share of the bar below it is
  /// extra dim.
  static const double boundary = 0.4;

  /// The backlight's lowest level (`DisplayBrightnessModel`).
  static const double backlightFloor = 0.01;

  /// The most software dimming takes the picture down to.
  static const double dimmingFloor = 0.25;

  /// The bar's value for a backlight and a software dimming level (1 is
  /// none). Any dimming puts it below the boundary, whatever the
  /// backlight: the dimming is what the bar there shows.
  static double value({required double backlight, required double dimming}) {
    if (dimming < 1) {
      final strength = (1 - dimming) / (1 - dimmingFloor);
      return boundary * (1 - strength.clamp(0.0, 1.0));
    }
    final above = (backlight - backlightFloor) / (1 - backlightFloor);
    return boundary + (1 - boundary) * above.clamp(0.0, 1.0);
  }

  /// The two levels the bar's [value] stands for.
  static ExtraDimLevels levels(double value) {
    final bar = value.clamp(0.0, 1.0);
    if (bar >= boundary) {
      final above = (bar - boundary) / (1 - boundary);
      return ExtraDimLevels(
        backlight: backlightFloor + (1 - backlightFloor) * above,
        dimming: 1,
      );
    }
    return ExtraDimLevels(
      backlight: backlightFloor,
      dimming: 1 - strength(bar) * (1 - dimmingFloor),
    );
  }

  /// How far into extra dim the bar's [value] is: 0 at the boundary, 1 at
  /// the bottom.
  static double strength(double value) =>
      ((boundary - value) / boundary).clamp(0.0, 1.0);

  /// What the bar reads under the finger: the backlight's percent above
  /// the boundary, extra dim's strength in percent below it.
  static String readout(double value) => value >= boundary
      ? '${(levels(value).backlight * 100).round()}'
      : '${(strength(value) * 100).round()}';
}

@immutable
class ExtraDimLevels {
  const ExtraDimLevels({required this.backlight, required this.dimming});

  final double backlight;

  /// Software dimming; 1 is none.
  final double dimming;

  /// Whether deniald, which takes whole percents, sets both alike.
  bool sameAs(ExtraDimLevels other) =>
      (backlight * 100).round() == (other.backlight * 100).round() &&
      (dimming * 100).round() == (other.dimming * 100).round();

  @override
  bool operator ==(Object other) =>
      other is ExtraDimLevels &&
      other.backlight == backlight &&
      other.dimming == dimming;

  @override
  int get hashCode => Object.hash(backlight, dimming);

  @override
  String toString() => 'ExtraDimLevels($backlight, $dimming)';
}

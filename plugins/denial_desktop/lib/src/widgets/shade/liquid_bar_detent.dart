import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A stop partway down a [LiquidRangeBar]: going down, the level waits at
/// [at] while the finger pulls on for [resistance] pixels, and the bar
/// stretches toward it by up to [reach] pixels, as it does past an end.
/// Then it lets go, from where it waited. Going up it passes freely.
///
/// Below the stop the bar shows [belowIcon]; short notches on both edges
/// mark it, brighter as the finger pulls.
@immutable
class LiquidBarDetent {
  const LiquidBarDetent({
    required this.at,
    required this.belowIcon,
    this.resistance = 24,
    this.reach = 10,
  });

  /// Where the stop is, as a share of the bar from the bottom.
  final double at;
  final IconData belowIcon;
  final double resistance;
  final double reach;

  /// How far the bar stretches while the finger has pulled [pull] pixels
  /// past the stop: it gives at once, then stiffens, reaching [reach] as
  /// it lets go.
  double stretch(double pull) {
    final x = (pull / math.max(1.0, resistance)).clamp(0.0, 1.0);
    return reach * 1.5 * (1 - 1 / (1 + 2 * x));
  }

  @override
  bool operator ==(Object other) =>
      other is LiquidBarDetent &&
      other.at == at &&
      other.belowIcon == belowIcon &&
      other.resistance == resistance &&
      other.reach == reach;

  @override
  int get hashCode => Object.hash(at, belowIcon, resistance, reach);
}

/// What one move of the finger did at the stop.
enum DetentCrossing {
  none,

  /// The finger pulled far enough: the level goes on below the stop.
  brokeThrough,

  /// The level passed the stop going up.
  crossedUp,
}

/// A finger's drag along a bar with a [LiquidBarDetent]: the level it asks
/// for, unclamped as a drag past an end is, and how far it pulls on the
/// stop while the level waits there.
final class DetentDrag {
  DetentDrag(this.detent, double value) : _value = value;

  final LiquidBarDetent detent;
  double _value;
  double _pull = 0;
  bool _held = false;

  /// The level, as a share of the bar; below 0 or above 1 past an end.
  double get value => _value;

  /// Pixels the finger has pulled past the stop while the level waits.
  double get pull => _held ? _pull : 0;

  /// The pull's share of the resistance.
  double get tension =>
      _held ? (_pull / math.max(1.0, detent.resistance)).clamp(0.0, 1.0) : 0;

  /// Moves the finger [down] pixels (up is negative) along a bar [height]
  /// pixels tall.
  DetentCrossing move(double down, double height) {
    final scale = math.max(1.0, height);
    final at = detent.at;
    var crossing = DetentCrossing.none;
    var rise = -down / scale;
    for (var step = 0; rise != 0 && step < 4; step++) {
      if (_held) {
        _pull -= rise * scale;
        rise = 0;
        if (_pull <= 0) {
          // Back off the stop: the rest of the move goes up from it.
          rise = -_pull / scale;
          _pull = 0;
          _held = false;
          continue;
        }
        if (_pull >= detent.resistance) {
          // It lets go from the stop, by what the finger pulled beyond.
          _value = at - (_pull - detent.resistance) / scale;
          _pull = 0;
          _held = false;
          crossing = DetentCrossing.brokeThrough;
        }
        break;
      }
      final next = _value + rise;
      if (rise < 0 && _value >= at && next < at) {
        _held = true;
        _pull = 0;
        rise = next - at;
        _value = at;
        continue;
      }
      if (rise > 0 && _value < at && next >= at) {
        crossing = DetentCrossing.crossedUp;
      }
      _value = next;
      rise = 0;
    }
    return crossing;
  }
}

import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import 'models.dart' show DisplayOutput;

/// Maps the shade's existing brightness bar. The shell owns gestures, painting,
/// accessibility actions and the long press that opens display details.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrOne)
abstract interface class ShellBrightnessMapping {
  /// Called for a live bar with a known main output and backlight level.
  /// Watch any other levels with [ref]. Keep rounding state per [context]
  /// (scoped to this bar and output), not on the shared plugin instance.
  /// Clear it before returning null to use the standard backlight control.
  /// The shell also falls back for an invalid value or boundary.
  BrightnessSliderState? watch(
    BuildContext context,
    WidgetRef ref, {
    required DisplayOutput output,
    required double brightness,
  });
}

@immutable
final class BrightnessSliderState {
  const BrightnessSliderState({
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
    this.readout,
    this.valueText,
    this.boundary,
  });

  /// Position on the bar, from 0 (bottom) to 1 (top).
  final double value;

  /// The plugin owns all writes, including backlight changes. Preview here
  /// and commit in [onChangeEnd]. A change of output can interrupt a drag.
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  /// Short number under the finger and localized text for screen readers.
  /// Both take a bar position and default to the standard percentage.
  final String Function(double value)? readout;
  final String Function(double value)? valueText;
  final BrightnessBoundary? boundary;
}

/// Mark a stop strictly between 0 and 1. Pull down through it to continue
/// on the same bar with [belowIcon]. Upward travel is unrestricted.
@immutable
final class BrightnessBoundary {
  const BrightnessBoundary({required this.at, required this.belowIcon});

  final double at;
  final IconData belowIcon;
}

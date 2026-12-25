/// Where a window stands against an even spend. The rules came from
/// Forgerie's account meters (`quotaData.ts`, `meterModel.ts`).
library;

import 'quota_reading.dart';

/// The shortest first. A window the router adds later keeps its place after
/// these.
const _order = ['five_hour', 'seven_day'];

/// Said in place of the length: Fable's week is as long as the account's.
const _labels = {'weekly_fable': 'Fable'};

/// Used where the router does not say a window's length.
const _lengths = {
  'five_hour': Duration(hours: 5),
  'seven_day': Duration(days: 7),
};

/// How far from an even spend is still on it, in points. A window a minute
/// after its reset, at 99 % with 99.99 % of its time left, is not running dry.
const paceMargin = 8.0;

/// The account's week, which decides when it is drained.
const weekWindow = 'seven_day';

List<QuotaWindow> orderedWindows(Iterable<QuotaWindow> windows) => [
  for (final id in _order) ...windows.where((window) => window.id == id),
  ...windows.where((window) => !_order.contains(window.id)),
];

Duration? windowLength(QuotaWindow window) =>
    window.length ?? _lengths[window.id];

/// A window's short name: `5h`, `7d` or `Fable`.
String windowLabel(QuotaWindow window) {
  if (_labels[window.id] case final label?) return label;
  final seconds = windowLength(window)?.inSeconds;
  if (seconds != null && seconds > 0) {
    if (seconds % Duration.secondsPerDay == 0) {
      return '${seconds ~/ Duration.secondsPerDay}d';
    }
    if (seconds % Duration.secondsPerHour == 0) {
      return '${seconds ~/ Duration.secondsPerHour}h';
    }
  }
  return window.name;
}

/// A countdown in one unit, never two: `45m`, `3h`, `6d`.
String countdown(Duration left) {
  if (left <= Duration.zero) return 'now';
  final minutes = left.inMilliseconds / Duration.millisecondsPerMinute;
  if (minutes < 60) return '${minutes.round().clamp(1, 60)}m';
  final hours = (minutes / 60).round();
  if (hours < 24) return '${hours}h';
  return '${(minutes / 60 / 24).round().clamp(1, 1 << 30)}d';
}

/// What an even spend would have left now, 0 to 100. Null when the length is
/// not known, and once the reset has passed: a reading that is merely old
/// must not show every account about to waste its allowance.
double? evenSpend(QuotaWindow window, DateTime now) {
  final length = windowLength(window);
  final resetsAt = window.resetsAt;
  if (length == null || resetsAt == null || !resetsAt.isAfter(now)) return null;
  final left = resetsAt.difference(now).inMilliseconds / length.inMilliseconds;
  return left.clamp(0.0, 1.0) * 100;
}

enum Standing {
  even,

  /// More is left than an even spend uses before the reset.
  over,

  /// Empty, or it runs out before the reset.
  short,
}

Standing standing(QuotaWindow window, DateTime now) {
  if (window.remaining <= 0) return Standing.short;
  final pace = evenSpend(window, now);
  if (pace == null) return Standing.even;
  if (window.remaining - pace >= paceMargin) return Standing.over;
  if (pace - window.remaining >= paceMargin) return Standing.short;
  return Standing.even;
}

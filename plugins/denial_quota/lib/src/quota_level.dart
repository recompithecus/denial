/// What the tile says of the whole reading.
library;

import 'quota_pace.dart';
import 'quota_reading.dart';
import 'quota_refill.dart';

/// The least that is left of a week, 0 to 100, among the accounts in use.
/// Null when none of them reports one.
double? lowestWeek(QuotaReading reading) {
  double? lowest;
  for (final group in reading.pinnable) {
    for (final window in group.inUse?.windows ?? const <QuotaWindow>[]) {
      if (window.id != weekWindow) continue;
      if (lowest == null || window.remaining < lowest) {
        lowest = window.remaining;
      }
    }
  }
  return lowest;
}

/// The refills of all accounts, the first to expire first.
List<DateTime> allRefills(QuotaReading reading, DateTime now) => [
  for (final group in reading.pinnable)
    for (final account in group.accounts) ...liveRefills(account, now),
]..sort();

bool anyPin(QuotaReading reading, DateTime now) =>
    reading.pinnable.any((group) => group.pin?.inForce(now) ?? false);

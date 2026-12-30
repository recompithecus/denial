/// What spending one banked refill would do. Nothing here spends one. The
/// rules came from Forgerie's account meters (`resetModel.ts`).
library;

import 'quota_pace.dart';
import 'quota_reading.dart';

/// A refill that expires within this is about to be lost.
const refillSoon = Duration(days: 3);

/// Claude's name for Fable's week in a refill. No window has it as its id.
const _fableClears = 'seven_day_overage_included';
const _fableWindow = 'weekly_fable';

/// Why the service would refuse a refill now.
sealed class RefillHold {
  const RefillHold();
}

/// It takes them again at [until].
final class RefillCooldown extends RefillHold {
  const RefillCooldown(this.until);

  final DateTime until;
}

/// It takes them only near a limit.
final class RefillTooEarly extends RefillHold {
  const RefillTooEarly();
}

final class RefillPreview {
  const RefillPreview({
    required this.count,
    required this.expiresAt,
    required this.restarts,
    required this.before,
    required this.after,
    required this.hold,
  });

  /// How many the account has.
  final int count;

  /// When the first of them expires.
  final DateTime expiresAt;

  /// The windows start over; otherwise they keep their dates.
  final bool restarts;

  /// The windows it refills, now and after.
  final List<QuotaWindow> before;
  final List<QuotaWindow> after;
  final RefillHold? hold;

  /// The place of the longest window, which sets the date to plan around.
  int get longest {
    var best = before.length - 1;
    for (final (index, window) in before.indexed) {
      final length = windowLength(window) ?? Duration.zero;
      if (length > (windowLength(before[best]) ?? Duration.zero)) best = index;
    }
    return best;
  }
}

/// The refills of [account] that have not expired.
List<DateTime> liveRefills(QuotaAccount account, DateTime now) =>
    [...?account.refills?.expiresAt.where((at) => at.isAfter(now))]..sort();

bool expiresSoon(DateTime at, DateTime now) => !at.isAfter(now.add(refillSoon));

/// Null when the account has no refill, or nothing one would fill.
RefillPreview? refillPreview(QuotaAccount account, DateTime now) {
  final refills = account.refills;
  final live = liveRefills(account, now);
  if (refills == null || live.isEmpty) return null;
  final before = _cleared(orderedWindows(account.windows), refills.clears);
  if (before.every((window) => window.remaining >= 100)) return null;
  return RefillPreview(
    count: live.length,
    expiresAt: live.first,
    restarts: refills.restartsWindows,
    before: before,
    after: [
      for (final window in before)
        window.refilled(
          resetsAt: !refills.restartsWindows
              ? window.resetsAt
              : switch (windowLength(window)) {
                  final length? => now.add(length),
                  null => null,
                },
        ),
    ],
    hold: _hold(refills, now),
  );
}

List<QuotaWindow> _cleared(List<QuotaWindow> windows, Set<String>? clears) {
  if (clears == null) return windows;
  final named = [
    for (final window in windows)
      if (clears.contains(window.id)) window,
  ];
  // Inferred from the router's titles: "one Fable reset" clears only this.
  return named.isEmpty && clears.contains(_fableClears)
      ? [
          for (final window in windows)
            if (window.id == _fableWindow) window,
        ]
      : named;
}

RefillHold? _hold(QuotaRefills refills, DateTime now) {
  final until = refills.cooldownUntil;
  if (until != null && until.isAfter(now)) return RefillCooldown(until);
  return refills.applicableCount == 0 ? const RefillTooEarly() : null;
}

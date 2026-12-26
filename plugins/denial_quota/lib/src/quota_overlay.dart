/// What the user changed since the last reading. The router reads the
/// services on its own timer, so for a few minutes its reading still shows
/// what was before. The rules came from Forgerie's account meters
/// (`accountOverride.ts`, `redeemReset.ts`).
library;

import 'quota_reading.dart';

/// A change of a group's pin that the router confirmed.
sealed class PinChange {
  const PinChange(this.at);

  /// On the router's clock where it gave one, else on this device's.
  final DateTime at;
}

final class PinSet extends PinChange {
  PinSet(this.pin, {required this.applied}) : super(pin.setAt);

  final QuotaPin pin;

  /// The router sends work to it already; otherwise from its next poll.
  final bool applied;
}

final class PinCleared extends PinChange {
  const PinCleared(super.at);
}

/// [reading] with the later of [changes], by group id, laid over it. A
/// reading taken after a change wins.
QuotaReading withPinChanges(
  QuotaReading reading,
  Map<String, PinChange> changes,
) => reading.map((group) {
  final change = changes[group.id];
  if (change == null || !change.at.isAfter(reading.updatedAt)) return group;
  switch (change) {
    case PinCleared():
      return group.withPin(null);
    case PinSet(:final pin, :final applied):
      final pinned = group.withPin(pin);
      return applied && pin is ActivePin
          ? pinned.map(
              (account) => account.copyWith(selected: account.isAt(pin.email)),
            )
          : pinned;
  }
});

/// The name under which spent refills are kept.
String accountKey(String group, String email) =>
    '$group/${email.toLowerCase()}';

/// [reading] without the refills spent after it was taken: a second press
/// must not offer the one that is gone. [spent] has the times by
/// [accountKey].
QuotaReading withoutSpent(
  QuotaReading reading,
  Map<String, List<DateTime>> spent,
) => reading.map(
  (group) => group.map((account) {
    final gone = (spent[accountKey(group.id, account.email)] ?? const [])
        .where((at) => at.isAfter(reading.updatedAt))
        .length;
    final refills = account.refills;
    if (gone == 0 || refills == null) return account;
    final left = refills.expiresAt.skip(gone).toList();
    return account.copyWith(
      refills: () => left.isEmpty ? null : refills.withExpiries(left),
    );
  }),
);

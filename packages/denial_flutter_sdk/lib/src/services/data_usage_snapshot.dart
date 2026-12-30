import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

/// Where the SIM's cycle stands against its warning and limit, as
/// `org.divergence.Usage1.State` names it.
enum DataUsageState {
  /// Below the warning, or no warning set.
  ok,

  /// At or past the warning.
  warning,

  /// The limit was reached and mobile data is still on: the cut-off failed.
  reached,

  /// The limit turned mobile data off.
  cut,

  /// Turned on after the limit: no limit until the cycle ends.
  overridden;

  static DataUsageState parse(String value) => switch (value) {
    'warning' => warning,
    'reached' => reached,
    'cut' => cut,
    'overridden' => overridden,
    _ => ok,
  };
}

/// The current SIM's billing cycle as divergence counts it. Sizes are bytes.
/// [available] is false while divergence is not on the bus: then nothing
/// else is meaningful and the shell shows what it showed without it.
@immutable
class DataUsageSnapshot {
  const DataUsageSnapshot({
    this.available = false,
    this.interface = '',
    this.sim = '',
    this.cycleStart,
    this.cycleEnd,
    this.cycleDay = 1,
    this.received = 0,
    this.sent = 0,
    this.total = 0,
    this.warningBytes = 0,
    this.limitBytes = 0,
    this.state = DataUsageState.ok,
    this.dayUsed = 0,
    this.dayAllowance = 0,
    this.hasDayAllowance = false,
  });

  /// From `GetAll` on `org.divergence.Usage1`; missing properties keep
  /// [previous]'s values.
  factory DataUsageSnapshot.fromProperties(
    Map<String, DBusValue> properties, {
    DataUsageSnapshot previous = const DataUsageSnapshot(),
  }) {
    final used = properties['Used'];
    final (received, sent) = used is DBusStruct && used.children.length == 2
        ? (_bytes(used.children[0]), _bytes(used.children[1]))
        : (previous.received, previous.sent);
    return DataUsageSnapshot(
      available: true,
      interface: _string(properties['Interface']) ?? previous.interface,
      sim: _string(properties['Sim']) ?? previous.sim,
      cycleStart: _time(properties['CycleStart']) ?? previous.cycleStart,
      cycleEnd: _time(properties['CycleEnd']) ?? previous.cycleEnd,
      cycleDay: switch (properties['CycleDay']) {
        DBusByte(:final value) => value,
        _ => previous.cycleDay,
      },
      received: received,
      sent: sent,
      total: _bytesOr(properties['Total'], previous.total),
      warningBytes: _bytesOr(properties['WarningBytes'], previous.warningBytes),
      limitBytes: _bytesOr(properties['LimitBytes'], previous.limitBytes),
      state: switch (_string(properties['State'])) {
        final value? => DataUsageState.parse(value),
        null => previous.state,
      },
      dayUsed: _bytesOr(properties['DayUsed'], previous.dayUsed),
      dayAllowance: _bytesOr(properties['DayAllowance'], previous.dayAllowance),
      hasDayAllowance: switch (properties['HasDayAllowance']) {
        DBusBoolean(:final value) => value,
        _ => previous.hasDayAllowance,
      },
    );
  }

  final bool available;

  /// The link counted; empty while no data session is up.
  final String interface;

  /// The SIM counted; empty while no SIM is known.
  final String sim;

  /// The open cycle's first moment, local midnight.
  final DateTime? cycleStart;

  /// The next cycle's first moment.
  final DateTime? cycleEnd;
  final int cycleDay;
  final int received;
  final int sent;

  /// This cycle's total with the carrier's correction: what a limit counts.
  final int total;

  /// 0 for none.
  final int warningBytes;

  /// 0 for none. Kept while [state] is [DataUsageState.overridden].
  final int limitBytes;
  final DataUsageState state;

  /// Since local midnight, without the carrier's correction.
  final int dayUsed;

  /// The day's share of what the limit left at midnight. Passing it turns
  /// nothing off.
  final int dayAllowance;

  /// False without a limit, and while it is lifted.
  final bool hasDayAllowance;

  /// The share of the day's allowance used, 0 to 1.
  double get dayUsedFraction => dayAllowance > 0
      ? (dayUsed / dayAllowance).clamp(0.0, 1.0).toDouble()
      : 1;

  bool get hasLimit => limitBytes > 0;

  /// What is left before the limit, never below 0.
  int get leftBytes => hasLimit && total < limitBytes ? limitBytes - total : 0;

  /// The share of the limit used, 0 to 1; 0 without a limit.
  double get usedFraction =>
      hasLimit ? (total / limitBytes).clamp(0.0, 1.0).toDouble() : 0;

  @override
  bool operator ==(Object other) =>
      other is DataUsageSnapshot &&
      other.available == available &&
      other.interface == interface &&
      other.sim == sim &&
      other.cycleStart == cycleStart &&
      other.cycleEnd == cycleEnd &&
      other.cycleDay == cycleDay &&
      other.received == received &&
      other.sent == sent &&
      other.total == total &&
      other.warningBytes == warningBytes &&
      other.limitBytes == limitBytes &&
      other.state == state &&
      other.dayUsed == dayUsed &&
      other.dayAllowance == dayAllowance &&
      other.hasDayAllowance == hasDayAllowance;

  @override
  int get hashCode => Object.hash(
    available,
    interface,
    sim,
    cycleStart,
    cycleEnd,
    cycleDay,
    received,
    sent,
    total,
    warningBytes,
    limitBytes,
    state,
    dayUsed,
    dayAllowance,
    hasDayAllowance,
  );

  @override
  String toString() =>
      'DataUsageSnapshot(available: $available, total: $total, '
      'warning: $warningBytes, limit: $limitBytes, state: ${state.name})';
}

/// A signal of divergence's, for whoever tells the user.
@immutable
sealed class DataUsageEvent {
  const DataUsageEvent(this.used);

  /// The cycle's total when it happened.
  final int used;
}

/// The total reached the warning, once per cycle.
final class DataUsageWarningReached extends DataUsageEvent {
  const DataUsageWarningReached(super.used);
}

/// The total reached the limit; [cut] when mobile data went down.
final class DataUsageLimitReached extends DataUsageEvent {
  const DataUsageLimitReached(super.used, {required this.cut});
  final bool cut;
}

String? _string(DBusValue? value) => value is DBusString ? value.value : null;

int _bytes(DBusValue value) => switch (value) {
  DBusUint64(:final value) => value,
  DBusInt64(:final value) => value,
  DBusUint32(:final value) => value,
  _ => 0,
};

int _bytesOr(DBusValue? value, int fallback) =>
    value == null ? fallback : _bytes(value);

DateTime? _time(DBusValue? value) => switch (value) {
  DBusInt64(:final value) when value > 0 => DateTime.fromMillisecondsSinceEpoch(
    value * 1000,
  ),
  _ => null,
};

/// A size as people read it on a phone: decimal units, "6.8 GB", "740 MB",
/// "12 kB"; whole numbers below a gigabyte, one decimal above it, and no
/// ".0".
String formatDataAmount(int bytes, {String? locale}) {
  const kilo = 1000;
  const mega = kilo * kilo;
  const giga = mega * kilo;
  if (bytes >= giga) {
    final number = NumberFormat('0.#', locale).format(bytes / giga);
    return '$number GB';
  }
  if (bytes >= mega) return '${(bytes / mega).round()} MB';
  if (bytes >= kilo) return '${(bytes / kilo).round()} kB';
  return '$bytes B';
}

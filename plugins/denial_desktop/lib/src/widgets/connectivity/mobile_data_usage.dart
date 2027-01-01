import 'package:flutter/foundation.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../shade/quick_settings_tiles.dart' show QuickTileMeter;

/// The Mobile data tile's line and bar from divergence's count.
@immutable
class MobileDataUsageLine {
  const MobileDataUsageLine(
    this.subtitle, {
    this.short,
    this.meter,
    this.cutOff = false,
  });

  final String subtitle;

  /// The same on a tile too narrow for [subtitle].
  final String? short;
  final QuickTileMeter? meter;

  /// The limit took mobile data down: the tile shows the crossed-out
  /// signal.
  final bool cutOff;

  @override
  bool operator ==(Object other) =>
      other is MobileDataUsageLine &&
      other.subtitle == subtitle &&
      other.short == short &&
      other.meter == meter &&
      other.cutOff == cutOff;

  @override
  int get hashCode => Object.hash(subtitle, short, meter, cutOff);

  @override
  String toString() =>
      'MobileDataUsageLine($subtitle, $short, $meter, cut: $cutOff)';
}

/// What the tile says about the cycle's use, or null to keep its usual line
/// (the carrier, Off, Not connected). A locked SIM, an off radio and a
/// missing modem keep their line, and so does a device without divergence.
///
/// - With a limit: what is left, and a bar of what is used.
/// - At the limit: the bar turns red. "Off at 10 GB" only while
///   the link really is down (switched off, no session); while it is up,
///   "Still on, over limit".
/// - Turned on after the limit: "No limit to Jan 1", the bar full in
///   ink.
/// - With [shows] on today: what is left of the day's share, or how far past
///   it, and the bar follows; the cycle while divergence gives no share. The
///   lines at the limit are the same.
/// - No limit: what is used, with no bar.
/// - Mobile data off by hand, before the limit: "Off", with the bar.
MobileDataUsageLine? mobileDataUsageLine({
  required MobileNetworkSnapshot network,
  required DataUsageSnapshot usage,
  required AppLocalizations l10n,
  String? locale,
  MobileDataTileShows shows = MobileDataTileShows.cycle,
}) {
  if (!usage.available ||
      network.modemPath == null ||
      !network.radioPowered ||
      network.locked) {
    return null;
  }
  String amount(int bytes) => formatDataAmount(bytes, locale: locale);
  final dataOn = network.enabled;
  // As divergence judges it: switched off and no session up.
  final linkDown = !network.enabled && !network.connected;
  final today =
      shows == MobileDataTileShows.today &&
      usage.hasLimit &&
      usage.hasDayAllowance;
  final used = QuickTileMeter(
    fraction: today ? usage.dayUsedFraction : usage.usedFraction,
  );
  const full = QuickTileMeter(fraction: 1, atLimit: true);
  switch (usage.state) {
    // Also `reached` once the link is down: dmail is quicker to say so
    // than divergence's next count.
    case DataUsageState.cut || DataUsageState.reached when linkDown:
      return MobileDataUsageLine(
        l10n.mobileDataOffAtLimit(amount(usage.limitBytes)),
        short: l10n.mobileDataOffAtLimitShort,
        meter: full,
        cutOff: true,
      );
    case DataUsageState.cut || DataUsageState.reached:
      return MobileDataUsageLine(
        l10n.mobileDataLimitStillOn,
        short: l10n.mobileDataLimitStillOnShort,
        meter: full,
      );
    case DataUsageState.overridden:
      final end = usage.cycleEnd;
      if (end == null) break;
      return MobileDataUsageLine(
        l10n.mobileDataNoLimitUntil(shortMonth(l10n, end.month), end.day),
        short: l10n.mobileDataNoLimitShort,
        meter: const QuickTileMeter(fraction: 1),
      );
    case DataUsageState.ok || DataUsageState.warning:
      break;
  }
  if (!dataOn) {
    return usage.hasLimit
        ? MobileDataUsageLine(l10n.commonOff, meter: used)
        : null;
  }
  if (!usage.hasLimit) {
    return MobileDataUsageLine(l10n.mobileDataUsed(amount(usage.total)));
  }
  if (today) {
    final left = usage.dayAllowance - usage.dayUsed;
    return left >= 0
        ? MobileDataUsageLine(
            l10n.mobileDataLeftToday(amount(left)),
            short: l10n.mobileDataLeftTodayShort(amount(left)),
            meter: used,
          )
        : MobileDataUsageLine(
            l10n.mobileDataOverToday(amount(-left)),
            short: l10n.mobileDataOverTodayShort,
            meter: used,
          );
  }
  return MobileDataUsageLine(
    l10n.mobileDataLeft(amount(usage.leftBytes)),
    meter: used,
  );
}

/// The shell's short month, as its dates write it: "Jan".
String shortMonth(AppLocalizations l10n, int month) {
  final name = localizedMonth(l10n, month);
  return name.length <= 3 ? name : name.substring(0, 3);
}

/// Whether the limit was reached and not lifted. With data off, the limit
/// turned it off: `reached` too, until divergence next counts.
bool atDataLimit(DataUsageSnapshot usage) =>
    usage.state == DataUsageState.cut || usage.state == DataUsageState.reached;

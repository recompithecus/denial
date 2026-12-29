import 'package:flutter/foundation.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../shade/quick_settings_tiles.dart' show QuickTileMeter;

/// The Mobile data tile's line and bar from divergence's count.
@immutable
class MobileDataUsageLine {
  const MobileDataUsageLine(this.subtitle, {this.meter, this.cutOff = false});

  final String subtitle;
  final QuickTileMeter? meter;

  /// The limit took mobile data down: the tile shows the crossed-out
  /// signal.
  final bool cutOff;

  @override
  bool operator ==(Object other) =>
      other is MobileDataUsageLine &&
      other.subtitle == subtitle &&
      other.meter == meter &&
      other.cutOff == cutOff;

  @override
  int get hashCode => Object.hash(subtitle, meter, cutOff);

  @override
  String toString() => 'MobileDataUsageLine($subtitle, $meter, cut: $cutOff)';
}

/// What the tile says about the cycle's use, or null to keep its usual line
/// (the carrier, Off, Not connected). A locked SIM, an off radio and a
/// missing modem keep their line, and so does a device without divergence.
///
/// - With a limit: what is left, and a bar of what is used.
/// - At the limit: the bar turns red. "Off at 10 GB limit" only while
///   the link really is down (switched off, no session); while it is up,
///   "Limit reached, still on".
/// - Turned on after the limit: "No limit until Jan 1", the bar full in
///   ink.
/// - No limit: what is used, with no bar.
/// - Mobile data off by hand, before the limit: "Off", with the bar.
MobileDataUsageLine? mobileDataUsageLine({
  required MobileNetworkSnapshot network,
  required DataUsageSnapshot usage,
  required AppLocalizations l10n,
  String? locale,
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
  final used = QuickTileMeter(fraction: usage.usedFraction);
  const full = QuickTileMeter(fraction: 1, atLimit: true);
  switch (usage.state) {
    // Also `reached` once the link is down: dmail is quicker to say so
    // than divergence's next count.
    case DataUsageState.cut || DataUsageState.reached when linkDown:
      return MobileDataUsageLine(
        l10n.mobileDataOffAtLimit(amount(usage.limitBytes)),
        meter: full,
        cutOff: true,
      );
    case DataUsageState.cut || DataUsageState.reached:
      return MobileDataUsageLine(l10n.mobileDataLimitStillOn, meter: full);
    case DataUsageState.overridden:
      final end = usage.cycleEnd;
      if (end == null) break;
      // The shell's short month, as its dates write it: "Jan".
      final month = localizedMonth(l10n, end.month);
      return MobileDataUsageLine(
        l10n.mobileDataNoLimitUntil(
          month.length <= 3 ? month : month.substring(0, 3),
          end.day,
        ),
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
  return MobileDataUsageLine(
    l10n.mobileDataLeft(amount(usage.leftBytes)),
    meter: used,
  );
}

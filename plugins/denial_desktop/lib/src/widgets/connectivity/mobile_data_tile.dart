import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../desktop/settings_application.dart';
import '../shade/quick_settings_tiles.dart';
import '../shade/shade_live_scope.dart';
import 'mobile_data_usage.dart';

class MobileDataTile extends ConsumerStatefulWidget {
  const MobileDataTile({super.key, this.active = true});

  /// True while the tile is shown in an active shade page. When false, the
  /// tile avoids subscribing to live modem state.
  final bool active;

  @override
  ConsumerState<MobileDataTile> createState() => _MobileDataTileState();
}

class _MobileDataTileState extends ConsumerState<MobileDataTile> {
  bool _busy = false;
  bool _failed = false;
  Widget? _frozen;

  @override
  Widget build(BuildContext context) {
    if (!widget.active || !ShadeLiveScope.of(context)) {
      return _frozen ?? const SizedBox.shrink();
    }
    final state =
        ref.watch(mobileNetworkProvider).value ?? const MobileNetworkSnapshot();
    final usage =
        ref.watch(dataUsageProvider).value ?? const DataUsageSnapshot();
    final l10n = context.l10n;
    final line = _failed
        ? null
        : mobileDataUsageLine(
            network: state,
            usage: usage,
            l10n: l10n,
            locale: Localizations.localeOf(context).languageCode,
          );
    final subtitle = _failed
        ? l10n.mobileChangeFailed
        : line != null
        ? line.subtitle
        : state.modemPath == null
        ? l10n.mobileUnavailable
        : !state.radioPowered
        ? l10n.commonOff
        : state.locked
        ? l10n.simLocked
        : !state.enabled
        ? l10n.commonOff
        : state.connected
        ? (state.operatorName.isEmpty
              ? l10n.mobileConnected
              : state.operatorName)
        : l10n.mobileDisconnected;
    return _frozen = QuickTile(
      icon: line?.cutOff == true
          ? Icons.signal_cellular_off_rounded
          : Icons.network_cell_rounded,
      title: l10n.mobileData,
      subtitle: subtitle,
      meter: line?.meter,
      active: state.enabled && state.radioPowered,
      enabled: state.canToggle && !_busy,
      busy: _busy,
      wide: true,
      // With divergence counting, its page under Mobile network.
      onLongPress: usage.available
          ? () => openDenialSettingsPage(ref, dataUsageSettingsPage)
          : () => ConnectionSettingsPage.mobile.open(ref),
      // After a cut-off a tap turns data on with no question, as before:
      // divergence then lifts the limit until the cycle ends.
      onTap: () async {
        setState(() {
          _busy = true;
          _failed = false;
        });
        try {
          await ref
              .read(mobileNetworkServiceProvider)
              .setEnabled(!state.enabled);
        } on Object {
          if (mounted) setState(() => _failed = true);
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
    );
  }
}

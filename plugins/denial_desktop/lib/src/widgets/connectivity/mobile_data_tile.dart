import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../desktop/settings_application.dart';
import '../shade/quick_settings_tiles.dart';
import '../shade/shade_dialog_motion.dart';
import '../shade/shade_live_scope.dart';
import 'mobile_data_limit_dialog.dart';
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
            shows: ref.watch(
              shellSettingsProvider.select(
                (settings) => settings.mobileData.tileShows,
              ),
            ),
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
      shortSubtitle: line?.short,
      meter: line?.meter,
      active: state.enabled && state.radioPowered,
      enabled: state.canToggle && !_busy,
      busy: _busy,
      wide: true,
      // With divergence counting, its page under Mobile network.
      onLongPress: usage.available
          ? () => openDenialSettingsPage(ref, dataUsageSettingsPage)
          : () => ConnectionSettingsPage.mobile.open(ref),
      // Data the limit turned off goes on again only after a question.
      onTap: !state.enabled && atDataLimit(usage)
          ? _askAfterCutOff
          : () => _run(
              () => ref
                  .read(mobileNetworkServiceProvider)
                  .setEnabled(!state.enabled),
            ),
    );
  }

  void _askAfterCutOff() {
    final divergence = ref.read(dataUsageServiceProvider);
    final modem = ref.read(mobileNetworkServiceProvider);
    // divergence turns on only data it has seen go down. While it still says
    // `reached` it has not, so the tile turns data on after the answer.
    Future<void> turnOn() async {
      final unseen =
          mounted &&
          ref.read(dataUsageProvider).value?.state == DataUsageState.reached;
      await divergence.overrideCycle();
      if (unseen) await modem.setEnabled(true);
    }

    showShadeDialog(
      ref,
      context,
      keyName: 'mobile-data-limit',
      debugLabel: 'Mobile data limit',
      builder: (_, handle) => MobileDataLimitDialog(
        onTurnOn: () => _run(turnOn),
        onClose: handle.close,
      ),
    );
  }

  Future<void> _run(Future<void> Function() change) async {
    if (mounted) {
      setState(() {
        _busy = true;
        _failed = false;
      });
    }
    try {
      await change();
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

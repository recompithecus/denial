/// Data Saver: a square tile beside Mobile data, and a status-bar mark while
/// it is on. It keeps apps that are not on screen off mobile data, through
/// netgate; on a device without netgate neither shows.
library;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_flutter_sdk/system_services.dart';

import '../../desktop/settings_application.dart';
import '../shade/quick_settings_tiles.dart';

/// Whether this device has Data Saver: without netgate the grid has no tile.
final dataSaverAvailableProvider = Provider<bool>(
  (ref) => ref.watch(dataSaverProvider).value != null,
);

/// Tap turns Data Saver on or off; a long press opens the apps it is about.
class DataSaverTile extends ConsumerStatefulWidget {
  const DataSaverTile({super.key});

  @override
  ConsumerState<DataSaverTile> createState() => _DataSaverTileState();
}

class _DataSaverTileState extends ConsumerState<DataSaverTile> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(dataSaverProvider).value;
    return QuickTile(
      icon: Icons.data_saver_on_rounded,
      title: context.l10n.dataSaver,
      active: on ?? false,
      enabled: on != null && !_busy,
      busy: _busy,
      onTap: () => _set(!on!),
      onLongPress: () => openDenialSettingsPage(ref, dataAppsSettingsPage),
    );
  }

  Future<void> _set(bool enabled) async {
    setState(() => _busy = true);
    try {
      await ref.read(dataSaverServiceProvider).setEnabled(enabled);
    } on Object {
      // Refused or gone: the tile keeps showing what netgate last said.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// Data Saver's mark, before Wi-Fi in the status bar and on the lock
/// screen, while it is on.
class DataSaverStatusMark implements ShellStatusMark {
  const DataSaverStatusMark();

  @override
  String get id => 'denial_desktop.dataSaver';

  @override
  StatusMarkState? watch(BuildContext context, WidgetRef ref) =>
      ref.watch(dataSaverProvider).value ?? false
      ? StatusMarkState(
          icon: Icons.data_saver_on_rounded,
          label: context.l10n.dataSaver,
        )
      : null;
}

/// Data Saver: a square tile beside Mobile data and a status-bar mark
/// while it is on. Built and tested, but shown nowhere yet (Simon,
/// 2026-12-22): it keeps apps off mobile data in the background, and that
/// block (per-app, step 5 of the data saver design) does not exist. A
/// switch that blocks nothing would mislead. To show it, add
/// [DataSaverTile] to the quick-settings grid and [DataSaverStatusMark] to
/// the status marks, and back [dataSaverProvider] with the setting.
library;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/status_bar.dart';

import '../../desktop/settings_application.dart';
import '../shade/quick_settings_tiles.dart';

/// Whether Data Saver is on. Held in memory until the per-app block brings
/// its setting.
final dataSaverProvider = NotifierProvider<DataSaverSwitch, bool>(
  DataSaverSwitch.new,
);

class DataSaverSwitch extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

/// Tap turns Data Saver on or off; a long press opens Data usage.
class DataSaverTile extends ConsumerWidget {
  const DataSaverTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(dataSaverProvider);
    return QuickTile(
      icon: Icons.data_saver_on_rounded,
      title: context.l10n.dataSaver,
      active: on,
      onTap: () => ref.read(dataSaverProvider.notifier).toggle(),
      onLongPress: () => openDenialSettingsPage(ref, dataUsageSettingsPage),
    );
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
      ref.watch(dataSaverProvider)
      ? StatusMarkState(
          icon: Icons.data_saver_on_rounded,
          label: context.l10n.dataSaver,
        )
      : null;
}

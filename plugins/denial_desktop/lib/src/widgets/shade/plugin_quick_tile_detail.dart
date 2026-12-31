import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:denial_flutter_sdk/settings_pages.dart' show pluginSettingsPage;
import 'package:denial_flutter_sdk/system_services.dart';

import '../../desktop/settings_application.dart';
import '../connectivity/mobile_connection_dialog.dart';
import 'plugin_range_bar.dart';
import 'plugin_tile_panel_surface.dart';
import 'quick_settings_tiles.dart';
import 'shade_dialog_motion.dart';

/// A plugin can supply a custom panel or use the original row-based detail.
Widget pluginQuickTile(
  ShellQuickTile tile,
  QuickTileState state,
  WidgetRef ref,
) {
  final bar = switch (tile) {
    final ShellQuickTileRange range => range,
    _ => null,
  };
  final detail = tile is ShellQuickTileDetail
      ? () => openPluginQuickTileDetail(ref, tile)
      : null;
  Widget control(VoidCallback? hold) => bar != null
      ? pluginRangeBar(bar, state, hold)
      : QuickTile(
          key: ValueKey(tile.id),
          icon: state.icon,
          title: state.title,
          subtitle: state.subtitle,
          active: state.active,
          enabled: state.enabled,
          busy: state.busy,
          tint: state.tint,
          onTap: () => tile.activate(ref),
          onLongPress: hold,
        );

  if (tile case final ShellQuickTilePanel panel) {
    return Builder(
      key: ValueKey(tile.id),
      builder: (context) => control(() {
        ref.read(hapticsServiceProvider).heavyClick();
        showShadeDialog(
          ref,
          context,
          keyName: 'plugin-tile-panel:${tile.id}',
          debugLabel: 'Panel of ${tile.id}',
          builder: (_, handle) =>
              PluginTilePanelSurface(panel: panel, onClose: handle.close),
        );
      }),
    );
  }
  return control(detail);
}

/// Opens [tile]'s panel over the shade, once: a second long press while it
/// is open keeps the one there.
void openPluginQuickTileDetail(WidgetRef ref, ShellQuickTile tile) {
  assert(tile is ShellQuickTileDetail);
  ref.read(hapticsServiceProvider).heavyClick();
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        keyName: pluginQuickTileDetailKey(tile),
        debugLabel: '${tile.id} details',
        builder: (_, handle) =>
            PluginQuickTileDetailSurface(tile: tile, onClose: handle.close),
      );
}

/// The popup key of [tile]'s panel.
String pluginQuickTileDetailKey(ShellQuickTile tile) =>
    'plugin-tile-details:${tile.id}';

/// A plugin tile's panel, drawn as the Wi-Fi and Bluetooth dialogs are: the
/// title, a switch that does what a tap on the tile does, and the plugin's
/// rows as wide tiles. With a [QuickTileDetail.settingsPageId] it ends with
/// More settings, as Wi-Fi's does. It closes itself when the tile leaves
/// quick settings.
class PluginQuickTileDetailSurface extends ConsumerWidget {
  const PluginQuickTileDetailSurface({
    required this.tile,
    required this.onClose,
    this.openSettingsPage = openDenialSettingsPage,
    super.key,
  });

  final ShellQuickTile tile;
  final VoidCallback onClose;

  /// Opens a Settings page from the shade.
  final void Function(WidgetRef ref, String page) openSettingsPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = tile.watch(context, ref);
    final detail = (tile as ShellQuickTileDetail).watchDetail(context, ref);
    if (state == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onClose());
      return const SizedBox.shrink();
    }
    return MobileConnectionDialog(
      title: detail.title,
      powered: state.active,
      powerChanging: state.busy,
      onToggle: state.enabled && !state.busy ? () => tile.activate(ref) : null,
      onMoreSettings: switch (detail.settingsPageId) {
        final page? => () {
          onClose();
          openSettingsPage(ref, pluginSettingsPage(page));
        },
        null => null,
      },
      results: _DetailRows(
        detail: detail,
        onActivate: (row) =>
            (tile as ShellQuickTileDetail).activateDetailRow(ref, row),
      ),
    );
  }
}

class _DetailRows extends StatelessWidget {
  const _DetailRows({required this.detail, required this.onActivate});

  final QuickTileDetail detail;
  final ValueChanged<String> onActivate;

  @override
  Widget build(BuildContext context) {
    final gutter = QuickTileDialogGrid.maybeOf(context)!.gutter;
    Widget rows(List<QuickTileDetailRow> rows) => SliverList.separated(
      itemCount: rows.length,
      separatorBuilder: (_, _) => SizedBox(height: gutter),
      itemBuilder: (context, index) => _row(rows[index]),
    );
    return SliverMainAxisGroup(
      slivers: [
        if (detail.message case final message?)
          ConnectionEmpty(
            icon: message.icon,
            title: message.title,
            body: message.body,
          ),
        if (detail.loading) connectionLoading(context),
        for (final section in detail.sections)
          if (section.title case final title?)
            ConnectionSection(title: title, child: rows(section.rows))
          else
            SliverPadding(
              padding: EdgeInsets.only(top: gutter),
              sliver: rows(section.rows),
            ),
      ],
    );
  }

  Widget _row(QuickTileDetailRow row) => MobileConnectionTile(
    key: ValueKey(row.id),
    icon: row.icon,
    title: row.title,
    status: row.subtitle,
    semanticLabel: row.semanticLabel ?? _label(row),
    connected: row.selected,
    enabled: row.enabled,
    busy: row.busy,
    onTap: () => onActivate(row.id),
    actions: const [],
  );

  static String _label(QuickTileDetailRow row) => switch (row.subtitle) {
    final subtitle? => '${row.title}, $subtitle',
    null => row.title,
  };
}

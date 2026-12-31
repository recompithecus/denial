import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/mobile_quick_tile_layout.dart';
import 'plugin_range_bar.dart';
import 'plugin_tile_panel_surface.dart';
import 'quick_settings_tiles.dart';
import 'shade_dialog_motion.dart';

QuickSettingsGridItem? pluginQuickTile(
  BuildContext context,
  WidgetRef ref,
  ShellQuickTile tile,
) {
  final state = tile.watch(context, ref);
  if (state == null) return null;
  return QuickSettingsGridItem(
    id: tile.id,
    span: tile is ShellQuickTileRange
        ? QuickTileSpan.tall
        : QuickTileSpan.square,
    // The panel comes out of the tile this context belongs to.
    child: Builder(
      key: ValueKey(tile.id),
      builder: (context) {
        final onLongPress = switch (tile) {
          final ShellQuickTilePanel panel => () {
            ref.read(hapticsServiceProvider).heavyClick();
            showShadeDialog(
              ref,
              context,
              keyName: 'plugin-tile-panel:${tile.id}',
              debugLabel: 'Panel of ${tile.id}',
              builder: (_, handle) =>
                  PluginTilePanelSurface(panel: panel, onClose: handle.close),
            );
          },
          _ => null,
        };
        if (tile case final ShellQuickTileRange range) {
          return pluginRangeBar(range, state, onLongPress);
        }
        return QuickTile(
          icon: state.icon,
          title: state.title,
          subtitle: state.subtitle,
          active: state.active,
          enabled: state.enabled,
          busy: state.busy,
          onTap: () => tile.activate(ref),
          onLongPress: onLongPress,
        );
      },
    ),
  );
}

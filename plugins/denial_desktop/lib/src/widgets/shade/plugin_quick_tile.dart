import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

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
        return PluginQuickTile(
          state: state,
          onTap: () => tile.activate(ref),
          onLongPress: onLongPress,
        );
      },
    ),
  );
}

/// Keep the same tile and its running pour when the status changes.
class PluginQuickTile extends StatelessWidget {
  const PluginQuickTile({
    required this.state,
    required this.onTap,
    this.onLongPress,
    super.key,
  });

  final QuickTileState state;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final status = state.status;
    return Stack(
      fit: StackFit.expand,
      children: [
        QuickTile(
          icon: state.icon,
          title: state.title,
          subtitle: state.subtitle,
          active: state.active,
          enabled: state.enabled,
          busy: state.busy,
          tint: state.tint,
          onTap: onTap,
          onLongPress: onLongPress,
          semanticLabel: status == null
              ? null
              : <String>{
                  state.title,
                  ?state.subtitle,
                  status.label,
                }.reduce(context.l10n.commonTitleAndSubtitle),
        ),
        if (status != null)
          IgnorePointer(
            child: ExcludeSemantics(
              child: FractionallySizedBox(
                alignment: const AlignmentDirectional(0.8, -0.8),
                widthFactor: 0.25,
                heightFactor: 0.25,
                child: FittedBox(
                  child: ShellIcon(
                    status.isWarning
                        ? Icons.warning_amber_rounded
                        : Icons.info_outline_rounded,
                    color: state.active
                        ? context.shellTheme.onAction
                        : context.shellColors.panelText,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

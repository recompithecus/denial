import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'quick_settings_tiles.dart';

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

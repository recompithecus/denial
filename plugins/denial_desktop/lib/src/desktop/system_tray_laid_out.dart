import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:material_ui/material_ui.dart';

// What a tray item is when the surface around it lays it out
// (ShellTrayItemScope): the area it gets, the keys that press it, and its
// menu as the theme's floating panel.

/// One item as [scope] lays it out, pressed with Enter or Space by
/// [onActivate].
class LaidOutTrayItem extends StatefulWidget {
  const LaidOutTrayItem({
    required this.scope,
    required this.title,
    required this.icon,
    required this.menuOpen,
    required this.onActivate,
    super.key,
  });

  final ShellTrayItemScope scope;
  final String title;
  final Widget icon;
  final bool menuOpen;
  final VoidCallback onActivate;

  @override
  State<LaidOutTrayItem> createState() => _LaidOutTrayItemState();
}

class _LaidOutTrayItemState extends State<LaidOutTrayItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    // Above the item's own semantics, which say its name and what it does.
    includeFocusSemantics: false,
    onShowFocusHighlight: (focused) => setState(() => _focused = focused),
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onActivate();
          return null;
        },
      ),
    },
    child: widget.scope.builder(
      context,
      ShellTrayItemView(
        title: widget.title,
        icon: widget.icon,
        menuOpen: widget.menuOpen,
        focused: _focused,
      ),
    ),
  );
}

/// The menu's first line: whose it is. A bare icon does not say.
class TrayMenuOwner extends StatelessWidget {
  const TrayMenuOwner({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final density = ShellDensity.of(context);
    final space = theme.space(density);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.inset,
        space.panelPad,
        space.inset,
        space.panelPad,
      ),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DefaultTextStyle.of(context).style
            .merge(theme.type(density).body.style)
            .copyWith(color: theme.colors.textTertiary),
      ),
    );
  }
}

/// What a laid-out item's menu stands on: the panels' ground.
Color laidOutTrayGround(ShellThemeData theme) =>
    theme.veiled(theme.colors.panelBackground);

/// A menu entry as a row of the theme's floating panel: ink over it for a
/// pointer or a press, in the pill the theme's highlights are.
ButtonStyle laidOutTrayEntryStyle(
  BuildContext context, {
  required bool destructive,
  required OutlinedBorder shape,
}) {
  final theme = context.shellTheme;
  final colors = theme.colors;
  final density = ShellDensity.of(context);
  final space = theme.space(density);
  final states = theme.tokens.states;
  Color fill(Set<WidgetState> now) => now.contains(WidgetState.pressed)
      ? colors.panelText.withValues(alpha: states.veil)
      // The pointer moves the focus along: only a key's shows as one.
      : now.contains(WidgetState.hovered)
      ? colors.panelText.withValues(alpha: states.hover)
      : now.contains(WidgetState.focused)
      ? colors.panelText.withValues(alpha: states.veil)
      : ShellMediaColors.transparentDark;
  Color ink(Set<WidgetState> now, Color rest) =>
      now.contains(WidgetState.disabled)
      ? colors.textTertiary
      : theme.inkOn(destructive ? colors.performanceBad : rest, [
          laidOutTrayGround(theme),
          fill(now),
        ]);
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith(
      (now) => ink(now, colors.panelText),
    ),
    iconColor: WidgetStateProperty.resolveWith(
      (now) => ink(now, colors.textSecondary),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(fill),
    overlayColor: const WidgetStatePropertyAll(
      ShellMediaColors.transparentDark,
    ),
    textStyle: WidgetStatePropertyAll(
      DefaultTextStyle.of(context).style.merge(theme.type(density).title.style),
    ),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: space.inset, vertical: space.sm),
    ),
    minimumSize: WidgetStatePropertyAll(Size(space.xl * 9, 0)),
    maximumSize: WidgetStatePropertyAll(Size(space.xl * 15, double.infinity)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
    shape: WidgetStatePropertyAll(shape),
    alignment: AlignmentDirectional.centerStart,
  );
}

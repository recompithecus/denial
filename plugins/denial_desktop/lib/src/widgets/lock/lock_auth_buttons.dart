part of 'lock_screen_layer.dart';

class _MobileLockCancelButton extends StatelessWidget {
  const _MobileLockCancelButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
          child: Text(
            label,
            style: ShellText.base.copyWith(
              color: context.shellColors.textSecondary,
              fontSize: 13,
              fontWeight: context.nameWeight(FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileLockSubmitButton extends StatelessWidget {
  const _MobileLockSubmitButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.shellTheme.action,
            borderRadius: context.shellTheme.borderRadius(11),
          ),
          child: SizedBox(
            width: 42,
            height: 42,
            child: ShellBuiltInIcon(
              Icons.arrow_forward_rounded,
              size: 19,
              color: context.shellTheme.onAction,
            ),
          ),
        ),
      ),
    );
  }
}

/// The phone's password field on its sheet, for the lock and for an app: the
/// ground showing a little of the sheet, and what is written on the two.
Color _fieldFill(BuildContext context) =>
    context.shellColors.background.withValues(alpha: 0.72);
Color _fieldInk(BuildContext context, Color own) => context.shellTheme.inkOn(
  own,
  [context.shellColors.surfaceContainerLow, _fieldFill(context)],
);

/// The ink of a primary button that cannot be pressed yet, over [sheet]:
/// faint, and never gone.
Color _waitingInk(BuildContext context, Color own, Color sheet) => context
    .shellTheme
    .inkOn(own, [sheet, context.shellTheme.accentPalette.subtle], least: 1.8);

class _MobileLockPrimaryButton extends StatelessWidget {
  const _MobileLockPrimaryButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = ShellTheme.of(context).accentPalette;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: enabled ? context.shellTheme.action : accent.subtle,
            borderRadius: context.shellTheme.borderRadius(14),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: ShellText.base.copyWith(
                color: enabled
                    ? context.shellTheme.onAction
                    : _waitingInk(
                        context,
                        context.shellColors.textTertiary,
                        context.shellColors.surfaceContainerLow,
                      ),
                fontWeight: context.nameWeight(FontWeight.w700),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LockActionButton extends StatefulWidget {
  const _LockActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  final bool enabled;

  @override
  State<_LockActionButton> createState() => _LockActionButtonState();
}

class _LockActionButtonState extends State<_LockActionButton> {
  bool _highlighted = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && _highlighted;
    final accent = ShellTheme.of(context).accentPalette;
    final foreground = widget.enabled
        ? (widget.primary
              ? context.shellTheme.onAction
              : context.shellColors.textPrimary)
        : widget.primary
        ? _waitingInk(
            context,
            context.shellColors.textTertiary.withValues(alpha: 0.55),
            context.shellTheme.panelColor(context.shellColors.panelBackground),
          )
        : context.shellColors.textTertiary.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        mouseCursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _highlighted = value),
        onShowHoverHighlight: (value) => setState(() => _highlighted = value),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) {
                widget.onPressed();
              }
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onPressed : null,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Motion.tile,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: widget.primary
                  ? (widget.enabled ? context.shellTheme.action : accent.subtle)
                  : (active
                        ? context.shellColors.surfaceContainerHighest
                        : context.shellColors.surfaceContainerHigh),
              borderRadius: context.shellTheme.borderRadius(16),
              border: context.shellTheme.flowBorder(focused: active),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ShellBuiltInIcon(widget.icon, size: 17, color: foreground),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.base.copyWith(
                      color: foreground,
                      fontWeight: context.nameWeight(FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _desktopLockPanelDecoration({
  required ShellThemeData theme,
  required ShellAccentPalette accent,
}) {
  return BoxDecoration(
    color: theme.panelColor(theme.colors.panelBackground),
    borderRadius: BorderRadius.circular(theme.panelRadius),
    border: Border.all(color: accent.outline),
  );
}

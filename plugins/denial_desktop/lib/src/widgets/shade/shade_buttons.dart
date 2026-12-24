part of 'quick_settings_tiles.dart';

class _TileDetailsButton extends StatefulWidget {
  const _TileDetailsButton({
    required this.expanded,
    required this.label,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color foreground;
  final VoidCallback onPressed;
  final bool? expanded;

  @override
  State<_TileDetailsButton> createState() => _TileDetailsButtonState();
}

class _TileDetailsButtonState extends State<_TileDetailsButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final shade = context.shellTokens.shade;
    return Semantics(
      button: true,
      label: widget.label,
      expanded: widget.expanded,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _focused
                  ? context.shellTheme.cardColor(
                      context.shellColors.surfaceContainerHighest,
                    )
                  : const Color(0x00000000),
              borderRadius: context.shellTheme.borderRadius(
                shade.detailsRadius,
              ),
              border: _focused
                  ? Border.all(color: context.shellTheme.focusLine)
                  : null,
            ),
            child: SizedBox.square(
              dimension: widget.expanded == null
                  ? shade.detailsSize
                  : shade.detailsExpandSize,
              child: ShellIcon(
                switch (widget.expanded) {
                  null => Icons.chevron_right_rounded,
                  true => Icons.expand_less_rounded,
                  false => Icons.expand_more_rounded,
                },
                size:
                    shade.detailsGlyph *
                    ShadeReferenceGeometry.tileIconScaleOf(context),
                color: widget.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact shade actions. Application-count prose belongs in the overview,
/// not in quick settings.
class ShadeActions extends StatefulWidget {
  const ShadeActions({
    super.key,
    required this.onOpenSettings,
    required this.onEdit,
    required this.onSave,
    required this.onOpenPower,
    this.editing = false,
  });

  final VoidCallback onOpenSettings;
  final VoidCallback onEdit;
  final VoidCallback onSave;
  final VoidCallback onOpenPower;
  final bool editing;

  @override
  State<ShadeActions> createState() => _ShadeActionsState();
}

class _ShadeActionsState extends State<ShadeActions>
    with SingleTickerProviderStateMixin {
  static const Duration _transitionDuration = Duration(milliseconds: 340);
  static const double _exitScale = 0.72;

  late final AnimationController _controller = MotionController(
    vsync: this,
    duration: Motion.scaled(_transitionDuration),
    value: widget.editing ? 1.0 : 0.0,
  );

  @override
  void didUpdateWidget(covariant ShadeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editing != widget.editing) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = widget.editing ? 1.0 : 0.0;
      } else if (widget.editing) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Shapes a button's opacity and scale for [raw] in `0..1` (0 hidden, 1 shown).
  (double opacity, double scale) _shape(double raw, {required bool entering}) {
    if (raw <= 0.0) return (0.0, _exitScale);
    if (raw >= 1.0) return (1.0, 1.0);
    if (entering) {
      final opacity = Motion.standard.transform(raw);
      final scale =
          _exitScale + (1.0 - _exitScale) * Curves.easeOutBack.transform(raw);
      return (opacity, scale);
    }
    final exit = Motion.leave.transform(1.0 - raw);
    return (1.0 - exit, 1.0 - (1.0 - _exitScale) * exit);
  }

  Widget _animatedButton({
    required double raw,
    required bool entering,
    required bool interactive,
    required String label,
    required IconData icon,
    bool primary = false,
    required VoidCallback? onPressed,
  }) {
    if (raw <= 0.0) {
      return SizedBox.square(
        dimension: context.shellTokens.shade.roundButtonSize,
      );
    }
    final (opacity, scale) = _shape(raw, entering: entering);
    Widget built = _RoundButton(
      label: label,
      icon: icon,
      primary: primary,
      opacity: opacity.clamp(0.0, 1.0),
      onPressed: onPressed,
    );
    if (scale != 1.0) {
      built = Transform.scale(scale: scale, child: built);
    }
    if (!interactive) {
      built = IgnorePointer(child: ExcludeSemantics(child: built));
    }
    return built;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shade = context.shellTokens.shade;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final toEdit =
            _controller.status == AnimationStatus.forward ||
            _controller.status == AnimationStatus.completed;
        // Normal buttons cascade out over 0.00..0.44; the save button blooms
        // in after they are gone over 0.52..1.00 (and symmetrically on exit).
        final settingsRaw = (1.0 - t / 0.34).clamp(0.0, 1.0);
        final editRaw = (1.0 - (t - 0.05) / 0.34).clamp(0.0, 1.0);
        final powerRaw = (1.0 - (t - 0.10) / 0.34).clamp(0.0, 1.0);
        final saveRaw = ((t - 0.52) / 0.48).clamp(0.0, 1.0);

        final normalInteractive = !widget.editing && t < 0.05;
        final saveInteractive = widget.editing && t > 0.95;

        return SizedBox(
          width: shade.roundButtonSize * 3 + shade.actionGap * 2,
          height: shade.roundButtonSize,
          child: Stack(
            alignment: AlignmentDirectional.centerEnd,
            clipBehavior: Clip.none,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _animatedButton(
                    raw: settingsRaw,
                    entering: !toEdit,
                    interactive: normalInteractive,
                    label: l10n.settingsShortcutActionOpenSettings,
                    icon: Icons.settings_rounded,
                    onPressed: widget.onOpenSettings,
                  ),
                  SizedBox(width: shade.actionGap),
                  _animatedButton(
                    raw: editRaw,
                    entering: !toEdit,
                    interactive: normalInteractive,
                    label: l10n.settingsShortcutInputCategoryEditing,
                    icon: Icons.edit_rounded,
                    onPressed: widget.onEdit,
                  ),
                  SizedBox(width: shade.actionGap),
                  // A blank icon here would hide the way to switch off.
                  ShellTrustedControls(
                    child: _animatedButton(
                      raw: powerRaw,
                      entering: !toEdit,
                      interactive: normalInteractive,
                      label: l10n.desktopOpenPowerControls,
                      icon: Icons.power_settings_new_rounded,
                      onPressed: widget.onOpenPower,
                    ),
                  ),
                ],
              ),
              if (saveRaw > 0.0)
                _animatedButton(
                  raw: saveRaw,
                  entering: toEdit,
                  interactive: saveInteractive,
                  label: l10n.lockEditorDone,
                  icon: Icons.check_rounded,
                  primary: true,
                  onPressed: widget.onSave,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RoundButton extends StatefulWidget {
  const _RoundButton({
    required this.label,
    required this.icon,
    this.primary = false,
    this.opacity = 1.0,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool primary;
  final double opacity;
  final VoidCallback? onPressed;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final theme = ShellTheme.of(context);
    final shade = theme.tokens.shade;
    final states = theme.tokens.states;
    final radius = theme.borderRadius(shade.roundButtonRadius);
    final alpha = widget.opacity.clamp(0.0, 1.0);
    Color fade(Color c) => alpha >= 1.0 ? c : c.withValues(alpha: c.a * alpha);
    // A theme that keeps the accent for what is on draws the primary
    // button a tier up, in ink.
    final filled = widget.primary && states.accentFills;
    final fillColor = filled
        ? context.shellTheme.action
        : widget.primary
        ? theme.surface(ShellSurfaceTier.tier2)
        : states.opaqueTiers
        ? theme.surface(ShellSurfaceTier.tier1)
        : theme.cardColor(context.shellColors.chip);
    final borderColor = _focused
        ? (states.accentFills
              ? context.shellTheme.focusLine
              : context.shellColors.textSecondary)
        : widget.primary ||
              !states.inFlowOutlines ||
              theme.transparencyMode == ShellTransparencyMode.glass
        ? null
        : context.shellColors.hairlineSoft;
    final iconColor = filled
        ? context.shellTheme.onAction
        : context.shellColors.panelText;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: fade(fillColor),
        borderRadius: radius,
        border: borderColor == null
            ? null
            : Border.all(color: fade(borderColor)),
      ),
      child: SizedBox(
        width: shade.roundButtonSize,
        height: shade.roundButtonSize,
        child: ShellIcon(
          widget.icon,
          color: fade(iconColor),
          size:
              shade.roundButtonGlyph *
              ShadeReferenceGeometry.inverseScaleOf(context),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: ShellBackdropBlur(
            grouped: BackdropGroup.of(context) != null,
            blur:
                !widget.primary &&
                theme.transparencyMode == ShellTransparencyMode.glass &&
                theme.effectivePanelOpacity < 1,
            borderRadius: radius,
            clipUnfiltered: false,
            child: RepaintBoundary(child: surface),
          ),
        ),
      ),
    );
  }
}

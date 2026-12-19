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
    final accent = ShellTheme.of(context).accent;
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
              borderRadius: context.shellTheme.borderRadius(10),
              border: _focused ? Border.all(color: accent) : null,
            ),
            child: SizedBox.square(
              dimension: widget.expanded == null ? 24 : 44,
              child: Icon(
                switch (widget.expanded) {
                  null => Icons.chevron_right_rounded,
                  true => Icons.expand_less_rounded,
                  false => Icons.expand_more_rounded,
                },
                size: 17 * ShadeReferenceGeometry.tileIconScaleOf(context),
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
      final opacity = Curves.easeOutCubic.transform(raw);
      final scale =
          _exitScale + (1.0 - _exitScale) * Curves.easeOutBack.transform(raw);
      return (opacity, scale);
    }
    final exit = Curves.easeInCubic.transform(1.0 - raw);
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
      return const SizedBox.square(dimension: 36);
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
          width: 36 * 3 + 12 * 2,
          height: 36,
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
                  const SizedBox(width: 12),
                  _animatedButton(
                    raw: editRaw,
                    entering: !toEdit,
                    interactive: normalInteractive,
                    label: l10n.settingsShortcutInputCategoryEditing,
                    icon: Icons.edit_rounded,
                    onPressed: widget.onEdit,
                  ),
                  const SizedBox(width: 12),
                  _animatedButton(
                    raw: powerRaw,
                    entering: !toEdit,
                    interactive: normalInteractive,
                    label: l10n.desktopOpenPowerControls,
                    icon: Icons.power_settings_new_rounded,
                    onPressed: widget.onOpenPower,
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
    final accent = theme.accentPalette;
    final radius = theme.borderRadius(18);
    final alpha = widget.opacity.clamp(0.0, 1.0);
    Color fade(Color c) => alpha >= 1.0 ? c : c.withValues(alpha: c.a * alpha);
    final fillColor = widget.primary
        ? accent.primary
        : theme.cardColor(context.shellColors.chip);
    final borderColor = _focused
        ? accent.primary
        : widget.primary ||
              theme.transparencyMode == ShellTransparencyMode.glass
        ? null
        : context.shellColors.hairlineSoft;
    final iconColor = widget.primary
        ? accent.onPrimary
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
        width: 36,
        height: 36,
        child: Icon(
          widget.icon,
          color: fade(iconColor),
          size: 20 * ShadeReferenceGeometry.inverseScaleOf(context),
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

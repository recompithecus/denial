part of 'shell_osk_panel.dart';

class _OskKeyCap extends StatelessWidget {
  const _OskKeyCap({
    required this.spec,
    this.deck = false,
    this.refined = false,
    this.keyHeight = 0,
    this.keyWidth = 0,
    this.spaceLabel,
    required this.shift,
    required this.ctrlArmed,
    required this.altArmed,
    this.superHeld = false,
    required this.ctrlOnSymbols,
    required this.enterAction,
    required this.pressed,
    this.preset = ShellOskClusterPreset.dpad,
    required this.onActivate,
  });

  final OskKeySpec spec;
  final bool deck;

  /// The sheet's look: see [_RefinedLook].
  final bool refined;

  /// The cap's drawn size.
  final double keyHeight;
  final double keyWidth;

  /// Shown on the space bar in place of its icon.
  final String? spaceLabel;
  final OskShift shift;
  final bool ctrlArmed;
  final bool altArmed;
  final bool superHeld;
  final bool ctrlOnSymbols;
  final DenialTextInputEnterAction enterAction;
  final bool pressed;

  /// The cluster preset the switch shows.
  final ShellOskClusterPreset preset;

  /// Types the key for assistive technology, which has no touch.
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    if (refined) return _refinedCap(context);
    final control = spec.control;
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final accentPalette = theme.accentPalette;
    final accent = ShellTheme.of(context).accent;
    final selected = spec.isSelected(
      shift: shift,
      ctrlArmed: ctrlArmed,
      altArmed: altArmed,
      superHeld: superHeld,
      ctrlOnSymbols: ctrlOnSymbols,
    );
    final enterActionAccent =
        control == OskControl.enter &&
        enterAction != DenialTextInputEnterAction.standard &&
        enterAction != DenialTextInputEnterAction.newline;
    final highlighted = selected || enterActionAccent;
    final capital = shift != OskShift.off;
    Color surface(Color color) => deck ? theme.cardColor(color) : color;
    var background = highlighted
        ? accentPalette.container
        : control == OskControl.space
        ? surface(colors.surfaceContainerHighest)
        : control != null
        ? surface(colors.surfaceContainer)
        : surface(colors.surfaceContainerHigh);
    if (pressed) {
      background = Color.lerp(
        background,
        highlighted
            ? accentPalette.onContainer
            : (deck ? accentPalette.container : accent),
        deck ? 0.85 : 0.4,
      )!;
    }
    final foreground = highlighted || (deck && pressed)
        ? accentPalette.onContainer
        : control == null || pressed
        ? colors.panelText
        : colors.textSecondary;
    final icon = switch (control) {
      OskControl.shift when shift == OskShift.locked =>
        Icons.keyboard_capslock_rounded,
      OskControl.enter => switch (enterAction) {
        DenialTextInputEnterAction.search => Icons.search_rounded,
        DenialTextInputEnterAction.go => Icons.arrow_forward_rounded,
        DenialTextInputEnterAction.send => Icons.send_rounded,
        DenialTextInputEnterAction.next => Icons.keyboard_tab_rounded,
        DenialTextInputEnterAction.done => Icons.check_rounded,
        DenialTextInputEnterAction.previous => Icons.arrow_back_rounded,
        DenialTextInputEnterAction.standard ||
        DenialTextInputEnterAction.newline => Icons.keyboard_return_rounded,
      },
      _ => spec.icon,
    };

    final double? fontSize = deck && keyHeight > 0
        ? (spec.isShortcut
              ? (keyHeight * 0.21).clamp(12.0, 19.0)
              : spec.flex >= 28
              ? (keyHeight * 0.23).clamp(14.0, 22.0)
              : (keyHeight * 0.31).clamp(18.0, 30.0))
        : null;
    final double iconSize = deck && keyHeight > 0
        ? (keyHeight * 0.32).clamp(18.0, 30.0)
        : (spec.isShortcut ? 26.0 : 30.0);

    final content = _content(
      context,
      icon: icon,
      foreground: foreground,
      fontSize: fontSize,
      iconSize: iconSize,
      capital: capital,
    );
    final decoration = _decoration(
      context,
      background: background,
      highlighted: highlighted,
    );

    Widget cap = DecoratedBox(
      decoration: decoration,
      child: Center(child: content),
    );
    if (deck && pressed) {
      cap = Transform.scale(scale: 0.97, child: cap);
    }

    return Semantics(
      button: true,
      selected: selected,
      label: spec.semanticLabel(shift: shift, l10n: context.l10n),
      onTap: onActivate,
      child: cap,
    );
  }

  /// Two tiers, no outline: the keys that type in the lighter, the keys
  /// that act in the darker, swapped while pressed. Only a key that is on
  /// takes the accent, as Shift's filled arrow.
  Widget _refinedCap(BuildContext context) {
    final colors = context.shellColors;
    final control = spec.control;
    final selected = spec.isSelected(
      shift: shift,
      ctrlArmed: ctrlArmed,
      altArmed: altArmed,
      superHeld: superHeld,
      ctrlOnSymbols: ctrlOnSymbols,
    );
    final letterTier = control == null || control == OskControl.space;
    final foreground = selected
        ? context.shellTheme.accentPalette.primary
        : letterTier || pressed
        ? colors.panelText
        : colors.textSecondary;
    final count = ShellOskClusterPreset.values.length;
    return Semantics(
      button: true,
      selected: selected,
      label: control == OskControl.clusterSwitch
          ? '${oskClusterPresetName(preset)}, ${preset.index + 1} of $count'
          : spec.semanticLabel(shift: shift, l10n: context.l10n),
      onTap: onActivate,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: letterTier != pressed
              ? colors.surfaceContainerHighest
              : colors.surfaceContainer,
          borderRadius: context.shellTheme.borderRadius(_RefinedLook.radius),
          // A darker lower edge: a cap that presses.
          boxShadow: const [
            BoxShadow(color: ShellMediaColors.shadow, offset: Offset(0, 1)),
          ],
        ),
        child: Center(child: _refinedContent(context, foreground)),
      ),
    );
  }

  Widget _refinedContent(BuildContext context, Color foreground) {
    final colors = context.shellColors;
    final iconSize = math.max(
      12.0,
      math.min(
        math.min(_RefinedLook.iconSize, keyHeight * _RefinedLook.iconShare),
        keyWidth - 8,
      ),
    );
    Widget glyph(_GlyphShape shape) =>
        _Glyph(shape, size: iconSize, color: foreground);
    switch (spec.control) {
      case null:
        return _OskKeyLabel(
          label: spec.labelText(
            capital: shift != OskShift.off,
            ctrlArmed: false,
            l10n: context.l10n,
          ),
          color: foreground,
          size: _OskLabelSize.key,
          fontSize: math.min(
            _RefinedLook.letterSize,
            keyHeight * _RefinedLook.letterShare,
          ),
          weight: _RefinedLook.letterWeight,
        );
      case OskControl.space:
        final label = spaceLabel;
        if (label == null) return const SizedBox.shrink();
        return _OskKeyLabel(
          label: label,
          color: pressed ? colors.panelText : colors.textSecondary,
          size: _OskLabelSize.shortcut,
          fontSize: _RefinedLook.spaceLabelSize,
          weight: FontWeight.w400,
        );
      case OskControl.clusterSwitch:
        return _SwitchDots(
          active: preset.index,
          count: ShellOskClusterPreset.values.length,
          box: Size(keyWidth, keyHeight),
          color: foreground,
        );
      case OskControl.shift:
        return glyph(switch (shift) {
          OskShift.off => _GlyphShape.shift,
          OskShift.once => _GlyphShape.shiftOn,
          OskShift.locked => _GlyphShape.capsLock,
        });
      case OskControl.backspace:
        return glyph(_GlyphShape.backspace);
      case OskControl.language:
        return glyph(_GlyphShape.language);
      case OskControl.arrowUp:
        return glyph(_GlyphShape.up);
      case OskControl.arrowDown:
        return glyph(_GlyphShape.down);
      case OskControl.arrowLeft:
        return glyph(_GlyphShape.left);
      case OskControl.arrowRight:
        return glyph(_GlyphShape.right);
      case OskControl.enter:
        final action = _enterActionIcon;
        if (action == null) return glyph(_GlyphShape.enter);
        return Icon(action, color: foreground, size: iconSize);
      default:
        return _OskKeyLabel(
          label: _refinedLabel(context),
          color: foreground,
          size: _OskLabelSize.shortcut,
          fontSize: spec.isShortcut
              ? _RefinedLook.shortcutLabelSize
              : _RefinedLook.functionLabelSize,
          weight: _RefinedLook.labelWeight,
        );
    }
  }

  /// The Enter key's icon for an editor's action other than a new line.
  IconData? get _enterActionIcon => switch (enterAction) {
    DenialTextInputEnterAction.search => Icons.search_rounded,
    DenialTextInputEnterAction.go => Icons.arrow_forward_rounded,
    DenialTextInputEnterAction.send => Icons.send_rounded,
    DenialTextInputEnterAction.next => Icons.keyboard_tab_rounded,
    DenialTextInputEnterAction.done => Icons.check_rounded,
    DenialTextInputEnterAction.previous => Icons.arrow_back_rounded,
    DenialTextInputEnterAction.standard ||
    DenialTextInputEnterAction.newline => null,
  };

  /// A function key's word, in lower case like the letters at rest.
  String _refinedLabel(BuildContext context) {
    final l10n = context.l10n;
    final ctrlShown = ctrlArmed && ctrlOnSymbols;
    return switch (spec.control) {
      OskControl.pageUpKey => 'pg up',
      OskControl.pageDownKey => 'pg dn',
      OskControl.symbols when ctrlShown => l10n.oskControlKey.toLowerCase(),
      _ when spec.isShortcut =>
        spec
            .labelText(capital: false, ctrlArmed: false, l10n: l10n)
            .toLowerCase(),
      _ => spec.labelText(capital: false, ctrlArmed: ctrlShown, l10n: l10n),
    };
  }

  Widget _content(
    BuildContext context, {
    required IconData? icon,
    required Color foreground,
    required double? fontSize,
    required double iconSize,
    required bool capital,
  }) {
    final colors = context.shellColors;
    final control = spec.control;
    final Widget content;
    if (control == OskControl.superKey) {
      final labelSize = fontSize ?? 17.0;
      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.apps_rounded,
                color: foreground,
                size: labelSize * 1.25,
              ),
              const SizedBox(width: 6),
              Text(
                spec.labelText(
                  capital: capital,
                  ctrlArmed: false,
                  l10n: context.l10n,
                ),
                softWrap: false,
                style: ShellText.cardTitle.copyWith(
                  color: foreground,
                  fontSize: labelSize,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (control == OskControl.space && spaceLabel != null) {
      content = _OskKeyLabel(
        label: spaceLabel!,
        color: deck && pressed ? foreground : colors.textSecondary,
        size: _OskLabelSize.shortcut,
        fontSize: fontSize,
      );
    } else if (icon == null) {
      content = _OskKeyLabel(
        label: spec.labelText(
          capital: capital,
          ctrlArmed: ctrlArmed && ctrlOnSymbols,
          l10n: context.l10n,
        ),
        color: foreground,
        size: spec.isShortcut
            ? _OskLabelSize.shortcut
            : spec.flex >= 28
            ? _OskLabelSize.wide
            : _OskLabelSize.key,
        fontSize: fontSize,
      );
    } else {
      content = Icon(icon, color: foreground, size: iconSize);
    }

    return content;
  }

  BoxDecoration _decoration(
    BuildContext context, {
    required Color background,
    required bool highlighted,
  }) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final accentPalette = theme.accentPalette;
    final accent = ShellTheme.of(context).accent;
    final BoxDecoration decoration;
    if (deck) {
      final sheen = Color.alphaBlend(
        ShellMediaColors.contrastLight.withValues(alpha: 0.07),
        background,
      );
      decoration = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [pressed ? background : sheen, background],
        ),
        borderRadius: theme.borderRadius(12),
        border: Border.all(
          color: highlighted || pressed ? accent : colors.hairlineSoft,
        ),
        boxShadow: pressed
            ? [
                BoxShadow(
                  color: accentPalette.primary.withValues(alpha: 0.38),
                  blurRadius: 16,
                ),
              ]
            : null,
      );
    } else {
      decoration = BoxDecoration(
        color: background,
        borderRadius: theme.borderRadius(12),
        border: Border.all(
          color: highlighted || pressed ? accent : colors.hairlineSoft,
        ),
      );
    }

    return decoration;
  }
}

enum _OskLabelSize { key, wide, shortcut }

class _OskKeyLabel extends StatelessWidget {
  const _OskKeyLabel({
    required this.label,
    required this.color,
    required this.size,
    this.fontSize,
    this.weight,
  });

  final String label;
  final Color color;
  final _OskLabelSize size;
  final double? fontSize;

  /// The weight in place of [size]'s.
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) {
    final style = ShellText.cardTitle.copyWith(
      color: color,
      fontSize:
          fontSize ??
          switch (size) {
            _OskLabelSize.key => 25,
            _OskLabelSize.wide => 22.5,
            _OskLabelSize.shortcut => 17,
          },
      fontWeight:
          weight ??
          (size == _OskLabelSize.key ? FontWeight.w600 : FontWeight.w700),
      height: 1,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, softWrap: false, style: style),
      ),
    );
  }
}

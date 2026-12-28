part of 'shell_osk_panel.dart';

// The sheet in ShellKeyboardShape.flat (see OskLook): its key caps, its
// balloon and the bits of its strip. Denial's own shape, the deck's too, is in
// shell_osk_panel.dart.

/// Whether the theme draws the sheet flat.
bool _flatKeys(BuildContext context) =>
    context.shellTokens.components.keyboard == ShellKeyboardShape.flat;

/// A sheet key cap: two tiers of fill and no outline. The keys that type
/// stand in the lighter tier, the keys that act in the darker, and a
/// pressed key swaps them. Only a key that is on takes the accent, as
/// Shift's filled arrow.
class _SheetKeyCap extends StatelessWidget {
  const _SheetKeyCap(this.cap);

  final _OskKeyCap cap;

  @override
  Widget build(BuildContext context) {
    final spec = cap.spec;
    final selected = spec.isSelected(
      shift: cap.shift,
      ctrlArmed: cap.ctrlArmed,
      altArmed: cap.altArmed,
      superArmed: cap.superArmed,
      ctrlOnSymbols: cap.ctrlOnSymbols,
    );
    final colors = context.shellColors;
    final style = _SheetStyle.of(context);
    final letterTier =
        spec.control == null || spec.control == _OskControl.space;
    return Semantics(
      button: true,
      selected: selected,
      label: spec.semanticLabel(shift: cap.shift, l10n: context.l10n),
      onTap: cap.onActivate,
      child: ValueListenableBuilder<bool>(
        valueListenable: cap.pressed,
        builder: (context, pressed, _) {
          final tier = letterTier != pressed ? style.tier2 : style.tier1;
          final rest = letterTier || pressed
              ? colors.panelText
              : colors.textSecondary;
          final (:fill, :ink) = selected
              ? context.shellTheme.markOn(
                  context.shellTheme.painted(tier),
                  ground: context.shellTheme.painted(tier),
                  ink: _SheetStyle.accentOf(context),
                  rest: rest,
                )
              : (fill: tier, ink: rest);
          return DecoratedBox(
            decoration: BoxDecoration(
              color: fill == tier
                  ? tier
                  : Color.alphaBlend(fill, tier.withValues(alpha: 1)),
              borderRadius: style.keyRadius,
              // A darker lower edge: a cap that presses.
              boxShadow: const [
                BoxShadow(color: ShellMediaColors.shadow, offset: Offset(0, 1)),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Center(
                child: _content(
                  context,
                  style,
                  constraints.biggest,
                  ink,
                  pressed: pressed,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    _SheetStyle style,
    Size size,
    Color foreground, {
    required bool pressed,
  }) {
    final spec = cap.spec;
    final iconSize = OskLook.iconFor(size);
    Widget glyph(OskGlyphShape shape) =>
        OskGlyph(shape, size: iconSize, color: foreground);
    switch (spec.control) {
      case null:
        return _SheetLabel(
          spec.labelText(
            capital: cap.shift != _Shift.off,
            ctrlArmed: false,
            l10n: context.l10n,
          ),
          color: foreground,
          fontSize: math.min(
            style.letterSize,
            size.height * OskLook.letterShare,
          ),
          weight: style.medium,
        );
      case _OskControl.space:
        final label = cap.spaceLabel;
        if (label == null) return const SizedBox.shrink();
        return _SheetLabel(
          label,
          color: pressed
              ? context.shellColors.panelText
              : context.shellColors.textSecondary,
          fontSize: style.spaceLabelSize,
          weight: style.regular,
        );
      case _OskControl.shift:
        return glyph(switch (cap.shift) {
          _Shift.off => OskGlyphShape.shift,
          _Shift.once => OskGlyphShape.shiftOn,
          _Shift.locked => OskGlyphShape.capsLock,
        });
      case _OskControl.backspace:
        return glyph(OskGlyphShape.backspace);
      case _OskControl.language:
        return glyph(OskGlyphShape.language);
      case _OskControl.arrowUp:
        return glyph(OskGlyphShape.up);
      case _OskControl.arrowDown:
        return glyph(OskGlyphShape.down);
      case _OskControl.arrowLeft:
        return glyph(OskGlyphShape.left);
      case _OskControl.arrowRight:
        return glyph(OskGlyphShape.right);
      case _OskControl.superKey:
        // Denial's own mark, as on the deck.
        return SvgPicture.string(
          oskDenialMark,
          width: iconSize,
          height: iconSize,
          colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
        );
      case _OskControl.enter:
        final action = _enterActionIcon;
        if (action == null) return glyph(OskGlyphShape.enter);
        return ShellBuiltInIcon(
          action,
          color: foreground,
          size: iconSize,
          lines: true,
        );
      default:
        return _SheetLabel(
          _functionLabel(context),
          color: foreground,
          fontSize: spec.isShortcut
              ? style.shortcutLabelSize
              : style.functionLabelSize,
          weight: style.medium,
        );
    }
  }

  /// The Enter key's icon for an editor's action other than a new line.
  IconData? get _enterActionIcon => switch (cap.enterAction) {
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
  String _functionLabel(BuildContext context) {
    final spec = cap.spec;
    final l10n = context.l10n;
    final ctrlShown = cap.ctrlArmed && cap.ctrlOnSymbols;
    return switch (spec.control) {
      _OskControl.pageUpKey => 'pg up',
      _OskControl.pageDownKey => 'pg dn',
      _OskControl.symbols when ctrlShown => l10n.oskControlKey.toLowerCase(),
      _ when spec.isShortcut =>
        spec
            .labelText(capital: false, ctrlArmed: false, l10n: l10n)
            .toLowerCase(),
      _ => spec.labelText(capital: false, ctrlArmed: ctrlShown, l10n: l10n),
    };
  }
}

/// A cap's word, shrunk to fit a narrow key.
class _SheetLabel extends StatelessWidget {
  const _SheetLabel(
    this.label, {
    required this.color,
    required this.fontSize,
    required this.weight,
  });

  final String label;
  final Color color;
  final double fontSize;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        softWrap: false,
        style: ShellText.cardTitle.copyWith(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
          height: 1,
        ),
      ),
    ),
  );
}

/// The sheet's bubble: a balloon joined to the held key, its caps drawn
/// [inset] in from their rows. It rises out of the key in
/// the theme's micro time in and fades in its micro time out when the finger
/// lifts; a finger that slides on moves it at once.
class _BalloonLayer extends StatefulWidget {
  const _BalloonLayer({
    required this.popup,
    required this.capital,
    required this.width,
    required this.inset,
  });

  final ValueListenable<_Bubble?> popup;
  final bool capital;
  final double width;
  final double inset;

  @override
  State<_BalloonLayer> createState() => _BalloonLayerState();
}

class _BalloonLayerState extends State<_BalloonLayer>
    with TickerProviderStateMixin {
  late final _enter = AnimationController(
    vsync: this,
    duration: Duration.zero,
    value: 1,
  );
  late final _exit = AnimationController(vsync: this, duration: Duration.zero);
  _Bubble? _bubble;

  @override
  void initState() {
    super.initState();
    _bubble = widget.popup.value;
    widget.popup.addListener(_changed);
  }

  @override
  void didUpdateWidget(_BalloonLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.popup != widget.popup) {
      oldWidget.popup.removeListener(_changed);
      widget.popup.addListener(_changed);
      _changed();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final style = _SheetStyle.of(context);
    _enter.duration = style.balloonIn;
    _exit.duration = style.balloonOut;
  }

  @override
  void dispose() {
    widget.popup.removeListener(_changed);
    _enter.dispose();
    _exit.dispose();
    super.dispose();
  }

  bool get _animates => !MediaQuery.disableAnimationsOf(context);

  void _changed() {
    final next = widget.popup.value;
    if (next == null) {
      if (_bubble == null) return;
      if (_animates) {
        _exit.forward(from: 0).whenCompleteOrCancel(() {
          if (mounted && widget.popup.value == null && _exit.value == 1) {
            setState(() => _bubble = null);
          }
        });
      } else {
        setState(() => _bubble = null);
      }
      return;
    }
    final fresh = _bubble == null || _exit.isAnimating || _exit.value > 0;
    _exit.stop();
    _exit.value = 0;
    if (fresh && _animates) {
      _enter.forward(from: 0);
    } else if (fresh) {
      _enter.value = 1;
    }
    setState(() => _bubble = next);
  }

  @override
  Widget build(BuildContext context) {
    final bubble = _bubble;
    if (bubble == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox());
    }
    final rect = bubble.placed.rect;
    // The accents stand in the cells where the panel picks them.
    final shape = oskBalloonShape(
      Rect.fromLTRB(
        rect.left,
        rect.top + widget.inset,
        rect.right,
        rect.bottom - widget.inset,
      ),
      panelWidth: widget.width,
      letterSize: _SheetStyle.of(context).letterSize,
      choices: bubble.choices == null
          ? null
          : (left: bubble.left(widget.width), width: bubble.width),
    );
    return _Balloon(
      bubble: bubble,
      shape: shape,
      capital: widget.capital,
      enter: _enter,
      exit: _exit,
    );
  }
}

/// One balloon from the key up to a wider head.
class _Balloon extends StatelessWidget {
  const _Balloon({
    required this.bubble,
    required this.shape,
    required this.capital,
    required this.enter,
    required this.exit,
  });

  final _Bubble bubble;
  final OskBalloonShape shape;
  final bool capital;
  final Animation<double> enter;
  final Animation<double> exit;

  static const _curve = Motion.md3Emphasized;

  @override
  Widget build(BuildContext context) {
    final bounds = shape.bounds;
    final key = shape.key.shift(-bounds.topLeft);
    final head = shape.head.shift(-bounds.topLeft);
    final style = _SheetStyle.of(context);
    final balloon = CustomPaint(
      painter: OskBalloonPainter(
        shape: shape,
        origin: bounds.topLeft,
        color: style.tier2.withValues(alpha: 1),
        radius: style.keyRadius.topLeft.x,
      ),
    );
    final headRow = _headRow(context);
    return Positioned.fromRect(
      rect: bounds,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: Listenable.merge([enter, exit]),
          builder: (context, _) {
            final t = _curve.transform(enter.value);
            final scale = 0.6 + 0.4 * t;
            return Opacity(
              opacity: 1 - exit.value,
              child: ClipRect(
                clipper: OskRiseClipper(top: key.top * (1 - t)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(child: balloon),
                    Positioned.fromRect(
                      rect: head,
                      child: Opacity(
                        opacity: 0.4 + 0.6 * t,
                        child: Transform(
                          alignment: Alignment.bottomCenter,
                          transform: Matrix4.translationValues(
                            0,
                            head.height * 0.35 * (1 - t),
                            0,
                          )..multiply(Matrix4.diagonal3Values(scale, scale, 1)),
                          child: headRow,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// The key's character, or the accents with the chosen one lit by a
  /// light veil.
  Widget _headRow(BuildContext context) {
    final colors = context.shellColors;
    final choices = bubble.choices;
    final labels = choices == null
        ? [bubble.placed.spec.shownText(capital: capital)]
        : [
            for (final choice in choices)
              capital ? choice.toUpperCase() : choice,
          ];
    final style = _SheetStyle.of(context);
    final word = ShellText.cardTitle.copyWith(
      color: colors.panelText,
      fontSize: shape.glyph,
      fontWeight: style.medium,
      height: 1,
    );
    final mark = context.shellTheme.markOn(
      colors.panelText.withValues(alpha: style.veil),
      ground: style.tier2,
      ink: colors.panelText,
    );
    bool picked(int index) => choices != null && index == bubble.selected;
    return Row(
      children: [
        for (var index = 0; index < labels.length; index++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              decoration: BoxDecoration(
                color: picked(index) ? mark.fill : null,
                borderRadius: style.keyRadius,
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  labels[index],
                  softWrap: false,
                  style: picked(index) ? word.copyWith(color: mark.ink) : word,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The sheet's line between two suggestions: none beside an empty slot.
/// Over the keys it stands [lowered] with the words, toward the keys.
Widget _sheetDivider(
  BuildContext context, {
  required bool shown,
  required bool lowered,
}) => Padding(
  padding: EdgeInsets.only(top: lowered ? 6 : 0),
  child: SizedBox(
    width: 1,
    height: 20,
    child: shown ? ColoredBox(color: context.shellColors.hairlineSoft) : null,
  ),
);

/// The sheet's shortcut-row toggle: the outline terminal, lit by a light
/// veil, not the accent, while the row shows.
class _SheetShortcutsFace extends StatelessWidget {
  const _SheetShortcutsFace({required this.shown});

  final bool shown;

  @override
  Widget build(BuildContext context) =>
      _SheetSlotFace(OskGlyphShape.terminal, shown: shown);
}

/// A strip slot's face: an outline glyph, lit by a light veil, not the
/// accent, while what it toggles is on (the terminal row, the mic).
class _SheetSlotFace extends StatelessWidget {
  const _SheetSlotFace(this.shape, {required this.shown});

  final OskGlyphShape shape;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final style = _SheetStyle.of(context);
    final mark = context.shellTheme.markOn(
      colors.panelText.withValues(alpha: style.veil),
      ground: colors.panelBackground,
      ink: colors.panelText,
    );
    return AnimatedContainer(
      duration: context.shellTheme.tokens.motion.microIn,
      width: 40,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: shown ? mark.fill : null,
        borderRadius: style.keyRadius,
      ),
      child: OskGlyph(
        shape,
        size: OskLook.iconSize,
        color: shown ? mark.ink : colors.textSecondary,
      ),
    );
  }
}

/// Where a sheet cap of a key placed at [rect] is drawn: [inset] in from
/// its row's top and bottom.
Rect _sheetCapRect(Rect rect, double inset) =>
    Rect.fromLTRB(rect.left, rect.top + inset, rect.right, rect.bottom - inset);

/// The flat shape's fills, type, corners, veil and timing, from the shell
/// theme: the letters are the theme's heading in its medium weight, function
/// keys its body, the shortcut row its caption, the space bar and
/// suggestions its body and title in its regular weight. Keys are shapes set
/// into the pointer-sized base radius.
///
/// A password is typed on these keys, so a theme's extremes stop where a key
/// could no longer be read: sizes stay within [OskLook]'s, a strip's text
/// within its strip, and nothing shows longer than
/// [ShellMotionScale.longestEcho] after the finger lifts.
@immutable
class _SheetStyle {
  _SheetStyle.of(BuildContext context)
    : this._(
        context.shellTheme,
        context.shellTheme.type(ShellDensity.touch),
        MediaQuery.textScalerOf(context),
      );

  _SheetStyle._(ShellThemeData theme, ShellTypeSteps type, TextScaler scaler)
    : tier1 = _tier(theme, ShellSurfaceTier.tier1),
      tier2 = _tier(theme, ShellSurfaceTier.tier2),
      keyRadius = theme.borderRadius(
        theme.tokens.radii.nested(
          theme.tokens.radii.baseFor(ShellDensity.pointer),
        ),
      ),
      letterSize = math.max(OskLook.leastLetter, type.heading.size),
      functionLabelSize = _label(type.body, scaler),
      shortcutLabelSize = _label(type.caption, scaler),
      spaceLabelSize = _label(type.body, scaler),
      suggestionSize = _label(type.title, scaler),
      chipLabelSize = _label(type.title, scaler, OskLook.chipLine),
      medium = theme.tokens.type.medium,
      regular = theme.tokens.type.regular,
      veil = math.min(theme.tokens.states.veil, OskLook.mostVeil),
      pressHold = _echo(theme.tokens.motion.tuned.pressHold),
      balloonIn = _echo(theme.tokens.motion.microIn),
      balloonOut = _echo(theme.tokens.motion.microOut);

  /// The tier opaque where the theme's are, else in the scheme's colour as
  /// it is: the keys never take the card opacity, over which they could not
  /// be told apart.
  static Color _tier(ShellThemeData theme, ShellSurfaceTier tier) {
    final tokens = theme.tokens;
    if (tokens.states.opaqueTiers || tokens.surfaces == ShellSurfaces.opaque) {
      return theme.surface(tier);
    }
    return tier == ShellSurfaceTier.tier2
        ? theme.colors.surfaceContainerHighest
        : theme.colors.surfaceContainer;
  }

  /// The accent of a key that is on, moved in tone where it would not show
  /// on the caps: a Shift nobody sees is a password nobody can type.
  static Color accentOf(BuildContext context) => context.shellTheme.accentInk;

  /// A label in [step], large enough to read and, in the reader's text size,
  /// no taller than [line].
  static double _label(
    ShellTypeStep step,
    TextScaler scaler, [
    double line = OskLook.stripLine,
  ]) {
    final size = math.max(OskLook.leastLabel, step.size);
    final drawn = scaler.scale(size);
    return drawn <= line ? size : size * line / drawn;
  }

  static Duration _echo(Duration duration) =>
      duration < ShellMotionScale.longestEcho
      ? duration
      : ShellMotionScale.longestEcho;

  /// Keys that act, and keys that type; a press swaps them.
  final Color tier1;
  final Color tier2;
  final BorderRadius keyRadius;
  final double letterSize;
  final double functionLabelSize;
  final double shortcutLabelSize;
  final double spaceLabelSize;
  final double suggestionSize;
  final double chipLabelSize;
  final FontWeight medium;
  final FontWeight regular;

  /// Ink over a key or slot that is chosen or shown, as an alpha.
  final double veil;

  /// The least time a press shows, at every animation speed: it answers the
  /// finger, it does not move.
  final Duration pressHold;
  final Duration balloonIn;
  final Duration balloonOut;
}

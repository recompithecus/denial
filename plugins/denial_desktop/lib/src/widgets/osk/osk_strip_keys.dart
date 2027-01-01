part of 'shell_osk_panel.dart';

// The terminal row in the sheet's suggestion strip (OskStripRowPlan): the
// strip's toggle swaps the suggestions for one sideways row of keys. The
// keys go through the panel's own commit, so they reach the focused app as
// the shortcut keys always did.

const _stripKeySpecs = <OskStripKey, _OskKeySpec>{
  OskStripKey.escape: _escapeKey,
  OskStripKey.tab: _tabKey,
  OskStripKey.ctrl: _ctrlKey,
  OskStripKey.alt: _altKey,
  OskStripKey.left: _leftKey,
  OskStripKey.up: _upKey,
  OskStripKey.down: _downKey,
  OskStripKey.right: _rightKey,
  OskStripKey.pipe: _OskKeySpec.text('|'),
  OskStripKey.tilde: _OskKeySpec.text('~'),
  OskStripKey.slash: _OskKeySpec.text('/'),
  OskStripKey.minus: _OskKeySpec.text('-'),
  OskStripKey.home: _homeKey,
  OskStripKey.end: _endKey,
  OskStripKey.pageUp: _pageUpKey,
  OskStripKey.pageDown: _pageDownKey,
  OskStripKey.delete: _deleteKey,
};

/// The strip while the terminal row shows: the row from the strip's left
/// edge to the toggle on the right, under the mic where there is one.
/// While dictating, the words heard take the row's place and cancel the
/// toggle's; the row returns when dictation ends.
class _StripKeysBar extends StatelessWidget {
  const _StripKeysBar({
    required this.geometry,
    required this.ctrlArmed,
    required this.altArmed,
    required this.onDown,
    required this.onKey,
    required this.actsOnce,
    required this.onShortcuts,
    this.dictation = _noDictation,
  });

  final _OskGeometry? geometry;
  final bool ctrlArmed;
  final bool altArmed;
  final VoidCallback onDown;
  final ValueChanged<_OskKeySpec> onKey;

  /// A held key does not repeat: Shift is down for one key.
  final ValueGetter<bool> actsOnce;
  final VoidCallback onShortcuts;
  final _DictationParts dictation;

  @override
  Widget build(BuildContext context) {
    final letters = geometry?.rows.where((row) => row.length > 1).firstOrNull;
    final letterPitch = geometry?.pitch ?? 0.0;
    final gap = letters == null
        ? 6.0
        : math.max(0.0, letters[1].rect.left - letters[0].rect.right);
    // The letter rows' edge: the row's first key lines up with q.
    final edge = letters?.first.rect.left ?? gap;
    // The mic stands over the row's start: the first key stands past it,
    // and keys scrolled under it fade out at its edge.
    final mic = dictation.mic;
    final leading = mic == null ? 0.0 : _SuggestionStrip._toggleWidth;
    final middle = dictation.middle;
    return Row(
      children: [
        if (middle != null) ...[?mic, Expanded(child: middle)],
        if (middle == null)
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, constraints) => _StripKeys(
                      plan: OskStripRowPlan.of(
                        width: constraints.maxWidth,
                        letterPitch: letterPitch,
                        gap: gap,
                        start: math.max(edge, leading + gap),
                      ),
                      leading: leading,
                      ctrlArmed: ctrlArmed,
                      altArmed: altArmed,
                      onDown: onDown,
                      onKey: onKey,
                      actsOnce: actsOnce,
                    ),
                  ),
                ),
                if (mic != null)
                  Positioned(left: 0, top: 0, bottom: 0, child: mic),
              ],
            ),
          ),
        dictation.end ??
            _ShortcutsToggle(
              width: _SuggestionStrip._toggleWidth,
              shown: true,
              onTap: onShortcuts,
              sheet: true,
            ),
      ],
    );
  }
}

/// The row itself: it scrolls sideways, fades at an edge with more keys
/// past it, and slides in once as it opens.
class _StripKeys extends StatefulWidget {
  const _StripKeys({
    required this.plan,
    required this.leading,
    required this.ctrlArmed,
    required this.altArmed,
    required this.onDown,
    required this.onKey,
    required this.actsOnce,
  });

  final OskStripRowPlan plan;

  /// The width of a slot over the row's start; keys scrolled under it
  /// fade out at its right edge.
  final double leading;
  final bool ctrlArmed;
  final bool altArmed;
  final VoidCallback onDown;
  final ValueChanged<_OskKeySpec> onKey;

  /// A held key does not repeat: Shift is down for one key.
  final ValueGetter<bool> actsOnce;

  /// The row slides in this far, after the suggestions have gone: one
  /// structural move, its first fifth (60 of 300 ms) the suggestions'.
  static const slide = 24.0;
  static const openCurve = Interval(
    0.2,
    1,
    curve: Motion.md3EmphasizedDecelerate,
  );

  /// The fade at an edge with more keys past it.
  static const fade = 20.0;

  @override
  State<_StripKeys> createState() => _StripKeysState();
}

class _StripKeysState extends State<_StripKeys> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final list = ListView.builder(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.only(left: plan.start),
      itemExtent: plan.pitch,
      itemCount: plan.keys.length,
      itemBuilder: (context, index) {
        final spec = _stripKeySpecs[plan.keys[index]]!;
        return Padding(
          padding: EdgeInsets.only(right: plan.gap),
          child: Center(
            child: SizedBox(
              height: OskStripRowPlan.capHeight,
              child: _StripKeyCap(
                spec: spec,
                held:
                    (spec.control == _OskControl.ctrl && widget.ctrlArmed) ||
                    (spec.control == _OskControl.alt && widget.altArmed),
                onDown: widget.onDown,
                onKey: () => widget.onKey(spec),
                actsOnce: widget.actsOnce,
              ),
            ),
          ),
        );
      },
    );
    final faded = ListenableBuilder(
      listenable: _scroll,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => _fadeShader(bounds),
        child: child,
      ),
      child: list,
    );
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: still
          ? Duration.zero
          : context.shellTheme.tokens.motion.structural,
      builder: (context, value, child) {
        final t = _StripKeys.openCurve.transform(value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(_StripKeys.slide * (1 - t), 0),
            child: child,
          ),
        );
      },
      child: faded,
    );
  }

  Shader _fadeShader(Rect bounds) {
    final position = _scroll.hasClients ? _scroll.position : null;
    final offset = position?.pixels ?? 0.0;
    final max = position?.hasContentDimensions == true
        ? position!.maxScrollExtent
        : widget.plan.contentWidth - bounds.width;
    final fade = OskStripRowPlan.fadeAt(
      width: bounds.width,
      offset: offset,
      maxOffset: max,
      leading: widget.leading,
      fade: _StripKeys.fade,
    );
    const shown = Color(0xFFFFFFFF);
    const gone = Color(0x00FFFFFF);
    return LinearGradient(
      colors: const [gone, gone, shown, shown, gone],
      stops: [0, fade.hiddenTo, fade.shownFrom, fade.shownTo, 1],
    ).createShader(bounds);
  }
}

/// A row key in the theme's shape. The flat one has two tiers of fill, the
/// lighter for keys that type. A pressed key swaps tiers; so does a held Ctrl
/// or Alt, which also takes the accent: it stays down until the next key. Where
/// neither shows, it is marked as every other key that is on.
class _StripKeyCap extends StatefulWidget {
  const _StripKeyCap({
    required this.spec,
    required this.held,
    required this.onDown,
    required this.onKey,
    required this.actsOnce,
  });

  final _OskKeySpec spec;
  final bool held;
  final VoidCallback onDown;
  final VoidCallback onKey;

  /// A held key does not repeat: Shift is down for one key.
  final ValueGetter<bool> actsOnce;

  @override
  State<_StripKeyCap> createState() => _StripKeyCapState();
}

class _StripKeyCapState extends State<_StripKeyCap> {
  bool _pressed = false;
  bool _repeated = false;
  Timer? _repeat;

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  void _down(TapDownDetails _) {
    widget.onDown();
    setState(() {
      _pressed = true;
      _repeated = false;
    });
    if (!widget.spec.repeats) return;
    _repeat = Timer(_ShellOskPanelState._repeatDelay, () {
      if (widget.actsOnce()) {
        _repeated = true;
        widget.onKey();
        return;
      }
      _repeat = Timer.periodic(_ShellOskPanelState._repeatInterval, (_) {
        _repeated = true;
        widget.onKey();
      });
      _repeated = true;
      widget.onKey();
    });
  }

  void _release() {
    _repeat?.cancel();
    _repeat = null;
    if (mounted) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final colors = context.shellColors;
    final letterTier = spec.control == null;
    // Denial's own cap, as the shortcut row above the keys has it.
    if (!_flatKeys(context)) {
      return _gestures(
        _OskKeyCap(
          spec: spec,
          shift: _Shift.off,
          ctrlArmed: widget.held,
          altArmed: widget.held,
          ctrlOnSymbols: false,
          enterAction: DenialTextInputEnterAction.standard,
          pressed: AlwaysStoppedAnimation(_pressed),
          onActivate: widget.onKey,
        ),
      );
    }
    final theme = context.shellTheme;
    final style = _SheetStyle.of(context);
    Color tier({required bool lifted}) =>
        letterTier != lifted ? style.tier2 : style.tier1;
    final lifted = tier(lifted: _pressed || widget.held);
    final rest = letterTier || _pressed
        ? colors.panelText
        : colors.textSecondary;
    // Off, it lies on the other tier: the two are compared as they are painted.
    final off = theme.painted(tier(lifted: false));
    final own = theme.painted(lifted);
    final mark = widget.held
        ? theme.markOn(
            own,
            ground: off,
            ink: _SheetStyle.accentOf(context),
            rest: rest,
          )
        : (fill: own, ink: rest);
    return Semantics(
      button: true,
      selected: widget.held,
      label: spec.semanticLabel(shift: _Shift.off, l10n: context.l10n),
      onTap: widget.onKey,
      child: _gestures(
        DecoratedBox(
          decoration: BoxDecoration(
            color: mark.fill == own ? lifted : Color.alphaBlend(mark.fill, off),
            borderRadius: style.keyRadius,
            // A darker lower edge: a cap that presses.
            boxShadow: const [
              BoxShadow(color: ShellMediaColors.shadow, offset: Offset(0, 1)),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) =>
                Center(child: _face(context, constraints.biggest, mark.ink)),
          ),
        ),
      ),
    );
  }

  Widget _gestures(Widget cap) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: _down,
    onTapUp: (_) {
      final repeated = _repeated;
      _release();
      if (!repeated) widget.onKey();
    },
    onTapCancel: _release,
    child: cap,
  );

  Widget _face(BuildContext context, Size size, Color color) {
    final shape = switch (widget.spec.control) {
      _OskControl.arrowLeft => OskGlyphShape.left,
      _OskControl.arrowUp => OskGlyphShape.up,
      _OskControl.arrowDown => OskGlyphShape.down,
      _OskControl.arrowRight => OskGlyphShape.right,
      _ => null,
    };
    if (shape != null) {
      return OskGlyph(shape, size: OskLook.iconFor(size), color: color);
    }
    final spec = widget.spec;
    final word = switch (spec.control) {
      null => spec.value ?? '',
      _OskControl.pageUpKey => 'pg up',
      _OskControl.pageDownKey => 'pg dn',
      _ =>
        spec
            .labelText(capital: false, ctrlArmed: false, l10n: context.l10n)
            .toLowerCase(),
    };
    return _SheetLabel(
      word,
      color: color,
      // A symbol at the suggestions' size, a word at the shortcut keys'.
      fontSize: spec.control == null
          ? _SheetStyle.of(context).suggestionSize
          : _SheetStyle.of(context).shortcutLabelSize,
      weight: _SheetStyle.of(context).medium,
    );
  }
}

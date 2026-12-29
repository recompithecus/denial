part of 'shell_osk_panel.dart';

// Dictation in the strip (DIRECTION.md, feature A): the mic at the strip's
// start, the waveform and then the live words in its middle while
// dictating, cancel in the end slot, and errors in words with Settings.

/// What the strip shows for dictation: [mic] at its start, [middle] in
/// place of the suggestions or the terminal row, [end] in place of the
/// terminal toggle. A null part leaves the strip's own.
typedef _DictationParts = ({Widget? mic, Widget? middle, Widget? end});

/// No dictation: the strip as it is.
const _DictationParts _noDictation = (mic: null, middle: null, end: null);

/// The bars of the waveform: [bar] wide, one every [step].
const double _waveBar = 3;
const double _waveStep = 6;

extension _PanelDictation on _ShellOskPanelState {
  /// Makes or drops the dictation for the panel's speech provider.
  void _syncDictation() {
    final speech = widget.speech;
    if (identical(speech, _speech)) return;
    _dictation?.dispose();
    _speech = speech;
    _dictation = speech == null
        ? null
        : OskDictation(
            speech,
            commit: _commitDictated,
            onStart: () => releaseModifiers(),
          );
  }

  /// A key: dictation ends, and what was heard lands before the key.
  void _dictationKey() {
    if (_dictationCommitting) return;
    _dictation?.keyEnds();
  }

  /// Types a dictated phrase at the caret, a space before it where the
  /// text before the caret does not end in one.
  void _commitDictated(String text) {
    final space =
        _typed.isNotEmpty &&
        _typed.trimRight() == _typed &&
        !_punctuation.contains(text[0]);
    final typed = space ? ' $text' : text;
    _dictationCommitting = true;
    _noteOskEdit();
    _dictationCommitting = false;
    widget.onKey?.call(ShellOskKeyIntent.text(typed));
    _update(() => _remember(typed));
  }

  /// Layout C's [strip] with the mic in [slots]' mic slot, over the left
  /// half; while dictating the words heard run from the mic to cancel at
  /// the right end, over the gap too.
  Widget _halvesWithDictation(OskHalvesSlots slots, Widget strip) {
    final mic = slots.mic;
    if (mic == null) return strip;
    final parts = _dictationParts(
      micWidth: OskHalvesSlots.micWidth,
      wordSize: OskHalvesStrip.wordSize,
    );
    final right = slots.third.right;
    final end = parts.end;
    final middle = parts.middle;
    return Stack(
      children: [
        if (middle == null)
          Positioned.fill(child: strip)
        else
          Positioned(
            left: mic.right,
            top: 0,
            bottom: 0,
            width: math.max(
              0.0,
              right - mic.right - (end == null ? 0 : OskHalvesSlots.micWidth),
            ),
            child: middle,
          ),
        if (parts.mic case final micSlot?)
          Positioned.fromRect(rect: mic, child: micSlot),
        if (end != null)
          Positioned(
            left: right - OskHalvesSlots.micWidth,
            top: 0,
            bottom: 0,
            width: OskHalvesSlots.micWidth,
            child: end,
          ),
      ],
    );
  }

  /// The strip's dictation parts with a mic slot [micWidth] wide, its
  /// words at [wordSize]; all null without a provider.
  _DictationParts _dictationParts({
    required double micWidth,
    required double wordSize,
  }) {
    final dictation = _dictation;
    if (dictation == null || !dictation.available) {
      return (mic: null, middle: null, end: null);
    }
    final error = dictation.error;
    return (
      mic: _MicSlot(
        width: micWidth,
        dictation: dictation,
        onDown: () => widget.onKeyDown?.call(),
      ),
      middle: error != null
          ? _DictationMessage(
              error: error,
              onSettings: () {
                dictation.clearError();
                widget.onDictationSettings?.call();
              },
            )
          : dictation.active
          ? _DictationMiddle(dictation: dictation, wordSize: wordSize)
          : null,
      end: dictation.active
          ? _CancelSlot(width: micWidth, onTap: dictation.cancel)
          : null,
    );
  }
}

/// The mic: starts and stops dictation. Lit by the toggle's veil while it
/// listens; crossed out while the microphone cannot be opened.
class _MicSlot extends StatelessWidget {
  const _MicSlot({
    required this.width,
    required this.dictation,
    required this.onDown,
  });

  final double width;
  final OskDictation dictation;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: dictation.active,
    label: context.l10n.oskDictation,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onDown(),
      onTap: dictation.toggle,
      child: SizedBox(
        width: width,
        child: Center(
          child: _flatKeys(context)
              ? _SheetSlotFace(
                  dictation.error == OskDictationError.micOff
                      ? OskGlyphShape.micOff
                      : OskGlyphShape.mic,
                  shown: dictation.active,
                )
              : _SlotFace(
                  dictation.error == OskDictationError.micOff
                      ? Icons.mic_off_rounded
                      : Icons.mic_rounded,
                  shown: dictation.active,
                ),
        ),
      ),
    ),
  );
}

/// Cancel, in the terminal toggle's slot while dictating.
class _CancelSlot extends StatelessWidget {
  const _CancelSlot({required this.width, required this.onTap});

  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n.commonCancel,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Center(
          child: _flatKeys(context)
              ? OskGlyph(
                  OskGlyphShape.close,
                  size: OskLook.iconSize,
                  color: context.shellColors.textSecondary,
                )
              : ShellBuiltInIcon(
                  Icons.close_rounded,
                  size: 24,
                  color: context.shellColors.textSecondary,
                  lines: false,
                ),
        ),
      ),
    ),
  );
}

/// The strip's middle while dictating: the microphone's level before the
/// first word and between phrases, then the words heard. Words the model
/// may still change are drawn in the secondary ink. A phrase that landed
/// rises out of the strip.
class _DictationMiddle extends StatelessWidget {
  const _DictationMiddle({required this.dictation, required this.wordSize});

  final OskDictation dictation;
  final double wordSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final style = _SheetStyle.of(context);
    final words = dictation.partial
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final text = TextStyle(
      fontFamily: ShellText.cardTitle.fontFamily,
      fontSize: wordSize,
      fontWeight: style.regular,
      height: 1,
    );
    final landed = dictation.landed;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (words.isEmpty)
          _Waveform(levels: dictation.levels, color: context.shellTheme.level)
        else
          _NewestWords(
            span: TextSpan(
              style: text,
              children: [
                for (var i = 0; i < words.length; i++)
                  TextSpan(
                    text: i == 0 ? words[i] : ' ${words[i]}',
                    style: TextStyle(
                      color: i < dictation.stableWords
                          ? colors.panelText
                          : colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        if (landed != null)
          _LandingPhrase(
            key: ValueKey(landed.$1),
            span: TextSpan(
              text: landed.$2,
              style: text.copyWith(color: colors.panelText),
            ),
          ),
      ],
    );
  }
}

/// [span] on one line: centred while it fits, else its newest words in
/// view, the oldest fading out at the left edge.
class _NewestWords extends StatelessWidget {
  const _NewestWords({required this.span});

  final InlineSpan span;

  /// Room left at each end, and the fade over the oldest words.
  static const double inset = 12;
  static const double fade = 24;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: span,
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      final room = math.max(0.0, constraints.maxWidth - 2 * inset);
      final over = width > room;
      final line = OverflowBox(
        alignment: over ? Alignment.centerRight : Alignment.center,
        minWidth: 0,
        maxWidth: double.infinity,
        child: Text.rich(span, maxLines: 1, softWrap: false),
      );
      final padded = Padding(
        padding: const EdgeInsets.symmetric(horizontal: inset),
        child: ClipRect(child: line),
      );
      if (!over) return padded;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => LinearGradient(
          colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
          stops: [0, fade / math.max(1.0, bounds.width)],
        ).createShader(bounds),
        child: padded,
      );
    },
  );
}

/// A phrase that landed: it rises out of the strip and fades.
class _LandingPhrase extends StatelessWidget {
  const _LandingPhrase({super.key, required this.span});

  final InlineSpan span;

  /// How far it rises.
  static const double rise = 10;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: still
            ? Duration.zero
            : context.shellTheme.tokens.motion.quick,
        curve: Motion.md3EmphasizedAccelerate,
        builder: (context, t, child) => Opacity(
          opacity: 1 - t,
          child: Transform.translate(
            offset: Offset(0, -rise * t),
            child: child,
          ),
        ),
        child: _NewestWords(span: span),
      ),
    );
  }
}

/// The microphone's level: one bar per sample, the newest at the right,
/// each [_waveBar] wide and [_waveStep] apart.
class _Waveform extends StatelessWidget {
  const _Waveform({required this.levels, required this.color});

  final List<double> levels;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _NewestWords.inset),
    child: CustomPaint(painter: _WavePainter(levels, color)),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.levels, this.color);

  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bars = math.max(0, (size.width / _waveStep).floor());
    // The tallest bar leaves 9 lp above and below it, and is never over 34.
    final tall = math.min(size.height - 18, 34.0);
    final paint = Paint()..color = color;
    for (var i = 0; i < bars; i++) {
      final sample = levels.length - bars + i;
      final level = sample < 0 ? 0.0 : levels[sample];
      final h = _waveBar + level * math.max(0.0, tall);
      final x = size.width - (bars - i) * _waveStep;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, _waveBar, h),
          const Radius.circular(_waveBar / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      !listEquals(oldDelegate.levels, levels) || oldDelegate.color != color;
}

/// An error in words, with Settings beside it.
class _DictationMessage extends StatelessWidget {
  const _DictationMessage({required this.error, required this.onSettings});

  final OskDictationError error;
  final VoidCallback onSettings;

  /// Between the words and Settings.
  static const double gap = 18;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final style = _SheetStyle.of(context);
    final l10n = context.l10n;
    final text = TextStyle(
      fontFamily: ShellText.cardTitle.fontFamily,
      // Denial's own shape has the shortcut keys' size.
      fontSize: _flatKeys(context) ? style.functionLabelSize : 17,
      height: 1,
    );
    final message = switch (error) {
      OskDictationError.micOff => l10n.oskDictationMicOff,
      OskDictationError.noModel => l10n.oskDictationNoModel,
      OskDictationError.unreachable => l10n.oskDictationUnreachable,
      OskDictationError.failed => l10n.oskDictationFailed,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _NewestWords.inset),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              message,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: text.copyWith(
                color: colors.textSecondary,
                fontWeight: style.regular,
              ),
            ),
          ),
          const SizedBox(width: gap),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSettings,
            child: Text(
              l10n.settingsApplicationTitle,
              style: text.copyWith(
                color: colors.panelText,
                fontWeight: style.medium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

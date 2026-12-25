part of 'lock_screen_layer.dart';

const List<LogicalKeyboardKey> _digitKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.digit0,
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

const List<LogicalKeyboardKey> _numpadKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.numpad0,
  LogicalKeyboardKey.numpad1,
  LogicalKeyboardKey.numpad2,
  LogicalKeyboardKey.numpad3,
  LogicalKeyboardKey.numpad4,
  LogicalKeyboardKey.numpad5,
  LogicalKeyboardKey.numpad6,
  LogicalKeyboardKey.numpad7,
  LogicalKeyboardKey.numpad8,
  LogicalKeyboardKey.numpad9,
];

/// A damped side-to-side shake, three swings that settle back to zero.
class _PinShakeOffset extends Animatable<Offset> {
  const _PinShakeOffset();

  @override
  Offset transform(double t) =>
      Offset(math.sin(t * math.pi * 6) * 13 * (1 - t), 0);
}

/// Dims the wallpaper toward the theme background as the stage appears,
/// repainting only this layer.
class _PinStageScrimPainter extends CustomPainter {
  _PinStageScrimPainter({required this.reveal, required this.color})
    : super(repaint: reveal);

  final Animation<double> reveal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final opacity = reveal.value.clamp(0.0, 1.0);
    if (opacity == 0) {
      return;
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: color.a * opacity),
    );
  }

  @override
  bool shouldRepaint(covariant _PinStageScrimPainter oldDelegate) =>
      oldDelegate.reveal != reveal || oldDelegate.color != color;
}

/// One dot per digit. A new digit pops its dot full with a ripple; a deleted
/// digit drains its dot with a small bump, the last first when several go at
/// once. Each dot repaints only its own layer.
class _PinDots extends StatefulWidget {
  const _PinDots({
    required this.length,
    required this.filled,
    required this.error,
  });

  final int length;
  final int filled;
  final bool error;

  @override
  State<_PinDots> createState() => _PinDotsState();
}

class _PinDotsState extends State<_PinDots> {
  /// Dots drained by the last change wait this long per dot after them.
  static const Duration _stagger = Duration(milliseconds: 45);

  late int _previous = widget.filled;

  @override
  void didUpdateWidget(covariant _PinDots oldWidget) {
    super.didUpdateWidget(oldWidget);
    _previous = oldWidget.filled;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final ink = widget.error
        ? ShellTelemetryColors.danger
        : _PinInk.of(context);
    return Semantics(
      label: context.l10n.lockPinProgress(widget.filled, widget.length),
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: ink),
          duration: still ? Duration.zero : const Duration(milliseconds: 150),
          builder: (context, ink, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < widget.length; index++)
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.shellTokens.lock.dotSpacing,
                  ),
                  child: _PinDot(
                    filled: index < widget.filled,
                    ink: ink!,
                    still: still,
                    drainDelay: index < _previous
                        ? _stagger * (_previous - 1 - index)
                        : Duration.zero,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinDot extends StatefulWidget {
  const _PinDot({
    required this.filled,
    required this.ink,
    required this.still,
    required this.drainDelay,
  });

  final bool filled;
  final Color ink;
  final bool still;
  final Duration drainDelay;

  @override
  State<_PinDot> createState() => _PinDotState();
}

class _PinDotState extends State<_PinDot> with TickerProviderStateMixin {
  late final AnimationController _fill = MotionController(
    vsync: this,
    duration: Motion.scaled(const Duration(milliseconds: 320)),
    reverseDuration: Motion.scaled(const Duration(milliseconds: 220)),
    value: widget.filled ? 1.0 : 0.0,
  );
  late final AnimationController _ripple = MotionController(
    vsync: this,
    duration: Motion.scaled(const Duration(milliseconds: 480)),
  );
  late final Animation<double> _disc = CurvedAnimation(
    parent: _fill,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  Timer? _drain;

  @override
  void didUpdateWidget(covariant _PinDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filled == widget.filled) {
      return;
    }
    _drain?.cancel();
    _drain = null;
    if (widget.still) {
      _fill.value = widget.filled ? 1.0 : 0.0;
    } else if (widget.filled) {
      _fill.forward();
      _ripple.forward(from: 0.0);
    } else if (widget.drainDelay == Duration.zero) {
      _fill.reverse();
    } else {
      _drain = Timer(widget.drainDelay, () {
        if (mounted && !widget.filled) _fill.reverse();
      });
    }
  }

  @override
  void dispose() {
    _drain?.cancel();
    _fill.dispose();
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = context.shellTokens.lock;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(look.dot),
        painter: _PinDotPainter(
          fill: _fill,
          disc: _disc,
          ripple: _ripple,
          ink: widget.ink,
          stroke: look.dotStroke,
        ),
      ),
    );
  }
}

class _PinDotPainter extends CustomPainter {
  _PinDotPainter({
    required this.fill,
    required this.disc,
    required this.ripple,
    required this.ink,
    required this.stroke,
  }) : super(repaint: Listenable.merge([fill, ripple]));

  final AnimationController fill;
  final Animation<double> disc;
  final Animation<double> ripple;
  final Color ink;

  /// The outline's and ripple's width.
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final level = fill.value;
    // Draining, the outline bumps out once as the ink leaves it.
    final bump = fill.status == AnimationStatus.reverse
        ? math.sin(math.pi * level) * 0.18
        : 0.0;
    final outline = radius * (0.84 + 0.16 * level + bump) - stroke / 2;
    canvas.drawCircle(
      center,
      outline,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = ink.withValues(alpha: ink.a * (0.55 + 0.45 * level)),
    );
    final discRadius = radius * disc.value;
    if (discRadius > 0.0) {
      canvas.drawCircle(
        center,
        discRadius,
        Paint()
          ..isAntiAlias = true
          ..color = ink.withValues(alpha: ink.a * level.clamp(0.0, 1.0)),
      );
    }
    final wave = ripple.value;
    if (wave > 0.0 && wave < 1.0) {
      final fade = (1.0 - wave) * (1.0 - wave);
      canvas.drawCircle(
        center,
        radius * (1.0 + 1.2 * Curves.easeOutCubic.transform(wave)),
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = ink.withValues(alpha: ink.a * 0.5 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PinDotPainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.disc != disc ||
      oldDelegate.ripple != ripple ||
      oldDelegate.ink != ink ||
      oldDelegate.stroke != stroke;
}

/// The keys' and dots' ink: light over the lock screen's darkened backdrop
/// unless a [PinKeypad] names its own.
class _PinInk extends InheritedWidget {
  const _PinInk({required this.color, required super.child});

  final Color color;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PinInk>()?.color ??
      ShellMediaColors.lightForeground;

  @override
  bool updateShouldNotify(_PinInk oldWidget) => color != oldWidget.color;
}

/// The lock screen's PIN dots and keypad for another place that takes a
/// PIN, such as setup: the same keys, in [ink], sized to the space given.
/// Typed digits stay with the caller, which says how many are [filled].
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.length,
    required this.filled,
    required this.ink,
    required this.deleteLabel,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    this.error = false,
    this.enabled = true,
  });

  final int length;
  final int filled;
  final Color ink;
  final String deleteLabel;
  final ValueChanged<int> onDigit;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final bool error;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _PinInk(
      color: ink,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Four rows of keys and the dots fill the height at most.
          final keySize = math
              .min(constraints.maxWidth * 0.25, constraints.maxHeight * 0.19)
              .clamp(48.0, 92.0)
              .toDouble();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PinDots(length: length, filled: filled, error: error),
              SizedBox(height: keySize * 0.3),
              _PinPad(
                keySize: keySize,
                reveal: kAlwaysCompleteAnimation,
                glass: false,
                enabled: enabled,
                onDigit: onDigit,
                leading: SizedBox.square(dimension: keySize),
                trailing: filled == 0
                    ? SizedBox.square(dimension: keySize)
                    : _PinIconKey(
                        size: keySize,
                        icon: Icons.backspace_outlined,
                        label: deleteLabel,
                        onPressed: onDelete,
                        onLongPress: onClear,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({
    required this.keySize,
    required this.reveal,
    required this.glass,
    required this.enabled,
    required this.onDigit,
    required this.leading,
    required this.trailing,
  });

  final double keySize;
  final Animation<double> reveal;

  /// Glass keys, as the lock screen's; plain ones where the backdrop is not
  /// the shell's own.
  final bool glass;
  final bool enabled;
  final ValueChanged<int> onDigit;
  final Widget leading;
  final Widget trailing;

  static const List<String> _letters = <String>[
    '',
    '',
    'ABC',
    'DEF',
    'GHI',
    'JKL',
    'MNO',
    'PQRS',
    'TUV',
    'WXYZ',
  ];

  /// Digits by slot, row by row; the empty slots hold [leading] and
  /// [trailing].
  static const _slots = <int?>[1, 2, 3, 4, 5, 6, 7, 8, 9, null, 0, null];

  Widget _grid(BuildContext context, Widget Function(int slot) key) {
    final look = context.shellTokens.lock;
    final columnGap = keySize * look.columnGap;
    final rowGap = keySize * look.rowGap;
    Widget row(int first) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        key(first),
        SizedBox(width: columnGap),
        key(first + 1),
        SizedBox(width: columnGap),
        key(first + 2),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(0),
        SizedBox(height: rowGap),
        row(3),
        SizedBox(height: rowGap),
        row(6),
        SizedBox(height: rowGap),
        row(9),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final glass = this.glass && theme.effectivePanelOpacity < 1.0;
    final keys = _grid(context, (slot) {
      final digit = _slots[slot];
      if (digit == null) return slot == 9 ? leading : trailing;
      return _PinDigitKey(
        size: keySize,
        digit: digit,
        letters: _letters[digit],
        enabled: enabled,
        glass: glass,
        onPressed: () => onDigit(digit),
      );
    });
    if (!glass) {
      return FadeSnapshot(opacity: reveal, child: keys);
    }
    // Live glass, as the panels have: a moving wallpaper shows through it.
    // Each key fades its own glass, beneath a snapshot of the labels; in
    // that snapshot a blur would have nothing behind it.
    final radius = BorderRadius.circular(keySize / 2);
    return Stack(
      alignment: Alignment.center,
      children: [
        BackdropGroup(
          child: _grid(
            context,
            (slot) => SizedBox.square(
              dimension: keySize,
              child: _slots[slot] == null
                  ? null
                  : ShellBackdropBlur(
                      grouped: true,
                      borderRadius: radius,
                      opacity: reveal,
                      separateChild: true,
                      clipUnfiltered: false,
                      child: const SizedBox.expand(),
                    ),
            ),
          ),
        ),
        FadeSnapshot(opacity: reveal, child: keys),
      ],
    );
  }
}

/// Responds on touch-down, like a dial pad: the highlight appears at once and
/// fades after release. Only the key's own layer repaints.
class _PinKeyPress extends StatefulWidget {
  const _PinKeyPress({
    required this.size,
    required this.enabled,
    required this.label,
    required this.onPressed,
    required this.builder,
    this.onLongPress,
  });

  final double size;
  final bool enabled;
  final String label;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final Widget Function(BuildContext context, Animation<double> press) builder;

  @override
  State<_PinKeyPress> createState() => _PinKeyPressState();
}

class _PinKeyPressState extends State<_PinKeyPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = MotionController(
    vsync: this,
    duration: Motion.scaled(ShellLockTokens.denial.keyRelease),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _press.duration = Motion.scaled(context.shellTokens.lock.keyRelease);
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _release() {
    // The key that completes a PIN can take its stage away before the lift.
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _press.value = 0;
    } else {
      _press.animateTo(0, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      onTap: widget.enabled ? widget.onPressed : null,
      onLongPress: widget.enabled ? widget.onLongPress : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: widget.enabled ? widget.onLongPress : null,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) {
              if (!widget.enabled) return;
              _press.value = 1;
              widget.onPressed();
            },
            onPointerUp: (_) => _release(),
            onPointerCancel: (_) => _release(),
            child: SizedBox.square(
              dimension: widget.size,
              child: RepaintBoundary(child: widget.builder(context, _press)),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinDigitKey extends StatelessWidget {
  const _PinDigitKey({
    required this.size,
    required this.digit,
    required this.letters,
    required this.enabled,
    required this.glass,
    required this.onPressed,
  });

  final double size;
  final int digit;
  final String letters;
  final bool enabled;

  /// The pad draws this key's glass beneath it; the key adds only the press.
  final bool glass;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final look = context.shellTokens.lock;
    final foreground = _PinInk.of(context);
    final ink = enabled
        ? foreground
        : foreground.withValues(alpha: look.keyDisabledInk);
    return _PinKeyPress(
      size: size,
      enabled: enabled,
      label: '$digit',
      onPressed: onPressed,
      builder: (context, press) => CustomPaint(
        painter: _PinKeyFillPainter(
          press: press,
          rest: foreground.withValues(
            alpha: glass ? 0 : (enabled ? look.keyRest : look.keyRestDisabled),
          ),
          pressed: foreground.withValues(
            alpha: glass ? look.keyPressedGlass : look.keyPressed,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$digit',
                style: ShellText.base.copyWith(
                  color: ink,
                  fontSize: size * look.digitShare,
                  height: 1.0,
                  fontWeight: look.digitWeight,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              SizedBox(
                height: size * look.lettersBox,
                child: letters.isEmpty
                    ? null
                    : Text(
                        letters,
                        style: ShellText.base.copyWith(
                          color: ink.withValues(alpha: ink.a * look.lettersInk),
                          fontSize: size * look.lettersShare,
                          height: 1.25,
                          fontWeight: look.lettersWeight,
                          letterSpacing: size * look.lettersTracking,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinIconKey extends StatelessWidget {
  const _PinIconKey({
    required this.size,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.onLongPress,
  });

  final double size;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final ink = _PinInk.of(context);
    final look = context.shellTokens.lock;
    return _PinKeyPress(
      size: size,
      enabled: true,
      label: label,
      onPressed: onPressed,
      onLongPress: onLongPress,
      builder: (context, press) => CustomPaint(
        painter: _PinKeyFillPainter(
          press: press,
          rest: ink.withValues(alpha: 0),
          pressed: ink.withValues(alpha: look.plainKeyPressed),
        ),
        child: Center(
          child: Icon(icon, size: size * look.keyGlyphShare, color: ink),
        ),
      ),
    );
  }
}

class _PinTextKey extends StatelessWidget {
  const _PinTextKey({
    required this.size,
    required this.label,
    required this.onPressed,
  });

  final double size;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = _PinInk.of(context);
    final look = context.shellTokens.lock;
    return _PinKeyPress(
      size: size,
      enabled: true,
      label: label,
      onPressed: onPressed,
      builder: (context, press) => CustomPaint(
        painter: _PinKeyFillPainter(
          press: press,
          rest: ink.withValues(alpha: 0),
          pressed: ink.withValues(alpha: look.plainKeyPressed),
        ),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: ShellText.base.merge(look.textKey).copyWith(color: ink),
          ),
        ),
      ),
    );
  }
}

class _PinKeyFillPainter extends CustomPainter {
  _PinKeyFillPainter({
    required this.press,
    required this.rest,
    required this.pressed,
  }) : super(repaint: press);

  final Animation<double> press;
  final Color rest;
  final Color pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final color = Color.lerp(rest, pressed, press.value)!;
    if (color.a == 0) {
      return;
    }
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 2,
      Paint()
        ..isAntiAlias = true
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _PinKeyFillPainter oldDelegate) =>
      oldDelegate.press != press ||
      oldDelegate.rest != rest ||
      oldDelegate.pressed != pressed;
}

class _PinLink extends StatelessWidget {
  const _PinLink({required this.label, required this.onPressed, this.color});

  final String label;
  final VoidCallback onPressed;

  /// Theme ink by default; the PIN stage passes its fixed light ink.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Padding(
              padding: context.shellTokens.lock.linkPadding,
              child: Text(
                label,
                style: ShellText.base
                    .merge(context.shellTokens.lock.link)
                    .copyWith(
                      color: color ?? context.shellColors.textSecondary,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

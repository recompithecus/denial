part of 'lock_screen_layer.dart';

/// The fills under a key's light label, at most this strong: any stronger
/// and the label is lost on them.
double _keyFill(double alpha) => math.min(alpha, 0.25);
double _pressedFill(double alpha) => math.min(alpha, 0.5);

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
    _press.duration = Motion.scaled(context.shellTokens.lock.shownKeyRelease);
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
    final theme = context.shellTheme;
    final rest = glass
        ? foreground.withValues(alpha: 0)
        : _PinInk.fill(
            context,
            _keyFill(enabled ? look.keyRest : look.keyRestDisabled),
          );
    final pressed = _PinInk.fill(
      context,
      _pressedFill(glass ? look.keyPressedGlass : look.keyPressed),
    );
    final surface = _PinInk.surfaceOf(context);
    final grounds = [
      Color.alphaBlend(rest, surface),
      if (enabled) Color.alphaBlend(pressed, surface),
    ];
    // A key that takes no digit now is fainter than one may be that does.
    final least = enabled ? 3.0 : 1.8;
    final ink = enabled
        ? foreground
        : theme.fadedInk(
            foreground,
            math.max(look.keyDisabledInk, 0.25),
            grounds,
            least: least,
          );
    final digitShare = look.digitShare.clamp(0.3, 0.9).toDouble();
    return _PinKeyPress(
      size: size,
      enabled: enabled,
      label: '$digit',
      onPressed: onPressed,
      builder: (context, press) => CustomPaint(
        painter: _PinKeyFillPainter(press: press, rest: rest, pressed: pressed),
        // Its label stays inside the key, the digit the larger part of it.
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$digit',
                  style: ShellText.base.copyWith(
                    color: ink,
                    fontSize: size * digitShare,
                    height: 1.0,
                    fontWeight: look.digitWeight,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                SizedBox(
                  height: size * math.min(look.lettersBox, 0.3),
                  child: letters.isEmpty
                      ? null
                      : Text(
                          letters,
                          style: ShellText.base.copyWith(
                            color: theme.fadedInk(
                              ink,
                              look.lettersInk,
                              grounds,
                              least: least,
                            ),
                            fontSize: size * math.min(look.lettersShare, 0.25),
                            height: 1.25,
                            fontWeight: look.lettersWeight,
                            letterSpacing:
                                size * look.lettersTracking.clamp(-0.1, 0.1),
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
          pressed: _PinInk.fill(context, _pressedFill(look.plainKeyPressed)),
        ),
        child: Center(
          child: ShellBuiltInIcon(
            icon,
            size: size * look.keyGlyphShare.clamp(0.25, 0.8),
            color: ink,
          ),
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
          pressed: _PinInk.fill(context, _pressedFill(look.plainKeyPressed)),
        ),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: ShellText.base
                .merge(look.textKey)
                .copyWith(
                  color: ink,
                  fontSize: look.textKey.fontSize?.clamp(8, size * 0.4),
                ),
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

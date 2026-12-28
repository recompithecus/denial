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

/// The keys' and dots' ink: light over the lock screen's darkened backdrop
/// unless a [PinKeypad] names its own.
class _PinInk extends InheritedWidget {
  const _PinInk({
    required this.color,
    required this.surface,
    required super.child,
  });

  final Color color;

  /// What the pad lies on.
  final Color surface;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PinInk>()?.color ??
      ShellMediaColors.lightForeground;

  static Color surfaceOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PinInk>()?.surface ??
      ShellMediaColors.darkness;

  /// A key's fill, the keys' ink at [alpha], no stronger than its label can
  /// be read on.
  static Color fill(BuildContext context, double alpha) {
    final ink = of(context);
    return context.shellTheme.tintUnder(ink.withValues(alpha: alpha), [
      ink,
    ], surfaceOf(context));
  }

  @override
  bool updateShouldNotify(_PinInk oldWidget) =>
      color != oldWidget.color || surface != oldWidget.surface;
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
    this.surface,
    this.error = false,
    this.enabled = true,
  });

  final int length;
  final int filled;
  final Color ink;

  /// What the pad lies on; when null the theme's background, or for an [ink]
  /// that is not to be read there, what that ink is meant for.
  final Color? surface;
  final String deleteLabel;
  final ValueChanged<int> onDigit;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final bool error;
  final bool enabled;

  Color _ground(BuildContext context) {
    final background = context.checkedTheme.colors.background;
    if (shellDrawnContrast(ink, background.withValues(alpha: 1)) >= 3) {
      return background;
    }
    return shellInkOn(ink, [ink]);
  }

  @override
  Widget build(BuildContext context) {
    return ShellTrustedControls(
      child: _PinInk(
        color: ink,
        surface: surface ?? _ground(context),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Four rows of keys and the dots fill the height at most.
            final keySize = math
                .min(constraints.maxWidth * 0.25, constraints.maxHeight * 0.19)
                .clamp(48.0, 92.0)
                .toDouble();
            final look = context.shellTokens.lock;
            // The keys first, then the gaps a theme sets, then the dots.
            final spare = constraints.maxHeight - keySize * 4.3;
            final rowGap = math.min(
              keySize * look.rowGap,
              math.max(0.0, spare - math.min(look.dot, keySize * 0.5)) / 3,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PinShrink(
                  height: math.max(0, spare - 3 * rowGap),
                  child: _PinDots(length: length, filled: filled, error: error),
                ),
                SizedBox(height: keySize * 0.3),
                _PinPad(
                  keySize: keySize,
                  columnGap: math.min(
                    keySize * look.columnGap,
                    math.max(0, constraints.maxWidth - 3 * keySize) / 2,
                  ),
                  rowGap: rowGap,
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
      ),
    );
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({
    required this.keySize,
    required this.columnGap,
    required this.rowGap,
    required this.reveal,
    required this.glass,
    required this.enabled,
    required this.onDigit,
    required this.leading,
    required this.trailing,
  });

  final double keySize;
  final double columnGap;
  final double rowGap;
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

  Widget _grid(Widget Function(int slot) key) {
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
    final keys = _grid((slot) {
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

class _PinLink extends StatelessWidget {
  const _PinLink({required this.label, required this.onPressed, this.color});

  final String label;
  final VoidCallback onPressed;

  /// Theme ink by default; the PIN stage passes its fixed light ink.
  final Color? color;

  static TextStyle _style(BuildContext context) =>
      ShellText.base.merge(context.shellTokens.lock.link);

  /// How tall a link is that wraps at [width].
  static double heightOf(BuildContext context, String label, double width) {
    final padding = context.shellTokens.lock.linkPadding;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(_style(context)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(0, width - padding.horizontal));
    final height = painter.height;
    painter.dispose();
    return height + padding.vertical;
  }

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
                style: _style(
                  context,
                ).copyWith(color: color ?? context.shellColors.textSecondary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

part of 'lock_screen_layer.dart';

/// The keypad stage's layout, shared by the device PIN and the SIM PIN.
class _PinStageFrame extends StatelessWidget {
  const _PinStageFrame({
    required this.reveal,
    required this.interactive,
    this.dock,
    required this.rise,
    required this.focusNode,
    required this.onKeyEvent,
    required this.icon,
    required this.title,
    required this.shakeOffset,
    required this.length,
    required this.filled,
    required this.error,
    required this.message,
    required this.messageColor,
    required this.enabled,
    required this.onDigit,
    required this.trailing,
    this.leading,
    this.link,
  });

  final Animation<double> reveal;
  final bool interactive;

  /// The third of the screen it stays in, over the wallpaper as it is.
  final Rect? dock;
  final Animation<Offset> rise;
  final FocusNode focusNode;
  final FocusOnKeyEventCallback onKeyEvent;
  final IconData icon;
  final String title;
  final Animation<Offset> shakeOffset;
  final int length;
  final int filled;
  final bool error;
  final String? message;
  final Color messageColor;
  final bool enabled;
  final ValueChanged<int> onDigit;
  final Widget Function(double keySize) trailing;
  final Widget Function(double keySize)? leading;
  final Widget? link;

  @override
  Widget build(BuildContext context) {
    // Never lighter than Denial's: the digits are light, and the wallpaper
    // can be too.
    final scrim = ShellMediaColors.darkness.withValues(
      alpha: math.max(
        context.shellTokens.lock.stageScrim,
        ShellLockTokens.denial.stageScrim,
      ),
    );
    final dock = this.dock;
    final docked = dock != null;
    return Positioned(
      left: dock?.left ?? 0,
      top: 0,
      width: dock?.width,
      right: docked ? null : 0,
      bottom: 0,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!docked)
            IgnorePointer(
              child: CustomPaint(
                painter: _PinStageScrimPainter(reveal: reveal, color: scrim),
              ),
            ),
          // The rise moves the layer outside the snapshots: a translation
          // inside one would be frozen at its start for the whole fade, and
          // the stage would jump into place when it ends.
          CompositedTranslation(
            translation: rise,
            devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            child: IgnorePointer(
              ignoring: !interactive,
              child: Focus(
                focusNode: focusNode,
                autofocus: true,
                onKeyEvent: onKeyEvent,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final link = this.link;
                    final fit = _PinFit.of(
                      context,
                      constraints.biggest,
                      docked: docked,
                      link: link != null,
                    );
                    return CustomMultiChildLayout(
                      delegate: _PinStageLayout(fit, docked: docked),
                      children: [
                        LayoutId(
                          id: _PinPart.head,
                          child: FadeSnapshot(
                            opacity: reveal,
                            child: _head(context, fit),
                          ),
                        ),
                        LayoutId(
                          id: _PinPart.pad,
                          child: _PinPad(
                            keySize: fit.keySize,
                            columnGap: fit.columnGap,
                            rowGap: fit.rowGap,
                            reveal: reveal,
                            glass: true,
                            enabled: enabled,
                            onDigit: onDigit,
                            leading:
                                leading?.call(fit.keySize) ??
                                SizedBox.square(dimension: fit.keySize),
                            trailing: trailing(fit.keySize),
                          ),
                        ),
                        if (link != null)
                          LayoutId(
                            id: _PinPart.link,
                            child: FadeSnapshot(
                              opacity: reveal,
                              child: _PinShrink(width: fit.width, child: link),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The glyph, the title, the dots and the message line.
  Widget _head(BuildContext context, _PinFit fit) {
    final message = this.message;
    final look = context.shellTokens.lock;
    return _PinShrink(
      width: fit.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ShellIcon(
            icon,
            size: fit.glyph,
            color: ShellMediaColors.lightForegroundSecondary,
          ),
          SizedBox(height: fit.glyphGap),
          _PinShrink(
            width: fit.width,
            height: fit.titleHeight,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: ShellText.base
                  .merge(look.title)
                  .copyWith(color: ShellMediaColors.lightForeground),
            ),
          ),
          SizedBox(height: fit.titleGap),
          CompositedTranslation(
            translation: shakeOffset,
            devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            child: _PinShrink(
              height: fit.dots,
              child: _PinDots(length: length, filled: filled, error: error),
            ),
          ),
          SizedBox(height: fit.dotsGap),
          SizedBox(
            height: fit.message,
            child: message == null
                ? null
                : Semantics(
                    liveRegion: true,
                    child: _PinShrink(
                      width: fit.width,
                      child: Text(
                        message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: ShellText.base
                            .merge(look.message)
                            .copyWith(color: messageColor),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// [child] at its own size, or drawn smaller where it is given less.
/// [width] is where its text wraps.
class _PinShrink extends StatelessWidget {
  const _PinShrink({
    this.width = double.infinity,
    this.height = double.infinity,
    required this.child,
  });

  final double width;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: height),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      ),
    ),
  );
}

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
    final message = this.message;
    final look = context.shellTokens.lock;
    final scrim = ShellMediaColors.darkness.withValues(alpha: look.stageScrim);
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
                child: SafeArea(
                  minimum: look.stageInsets,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final keySize = math
                          .min(
                            constraints.maxWidth * 0.25,
                            constraints.maxHeight * 0.11,
                          )
                          .clamp(64.0, 92.0)
                          .toDouble();
                      final compact = constraints.maxHeight < 600;
                      return Column(
                        children: [
                          // Docked, the title and dots sit just above the
                          // keys.
                          Spacer(flex: compact || docked ? 1 : 3),
                          FadeSnapshot(
                            opacity: reveal,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  icon,
                                  size: look.stageGlyph,
                                  color:
                                      ShellMediaColors.lightForegroundSecondary,
                                ),
                                SizedBox(height: look.stageGlyphGap),
                                Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: ShellText.base
                                      .merge(look.title)
                                      .copyWith(
                                        color: ShellMediaColors.lightForeground,
                                      ),
                                ),
                                SizedBox(height: look.titleGap),
                                CompositedTranslation(
                                  translation: shakeOffset,
                                  devicePixelRatio:
                                      MediaQuery.devicePixelRatioOf(context),
                                  child: _PinDots(
                                    length: length,
                                    filled: filled,
                                    error: error,
                                  ),
                                ),
                                SizedBox(height: look.dotsGap),
                                SizedBox(
                                  height: look.messageHeight,
                                  child: message == null
                                      ? null
                                      : Semantics(
                                          liveRegion: true,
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
                              ],
                            ),
                          ),
                          if (docked)
                            SizedBox(height: look.padGap)
                          else
                            Spacer(flex: compact ? 1 : 2),
                          _PinPad(
                            keySize: keySize,
                            reveal: reveal,
                            glass: true,
                            enabled: enabled,
                            onDigit: onDigit,
                            leading:
                                leading?.call(keySize) ??
                                SizedBox.square(dimension: keySize),
                            trailing: trailing(keySize),
                          ),
                          SizedBox(height: compact ? 10 : 22),
                          if (link case final link?)
                            FadeSnapshot(opacity: reveal, child: link),
                          SizedBox(height: compact ? 4 : 10),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

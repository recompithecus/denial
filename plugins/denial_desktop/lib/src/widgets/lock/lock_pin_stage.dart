part of 'lock_screen_layer.dart';

/// Mobile PIN entry: dots and a numeric keypad over the lock backdrop.
///
/// Digits stay in this widget until the PIN is complete, then reach deniald
/// as one response; the length comes from deniald, so the last digit submits.
/// Motion follows the shell rules: the stage fades through a snapshot and
/// moves its layer, and the shake only moves the dots' layer.
/// While it leaves, touches go through to the face behind it.
class _MobileLockPinStage extends ConsumerStatefulWidget {
  const _MobileLockPinStage({
    super.key,
    required this.reveal,
    required this.interactive,
    this.dock,
    required this.onBegin,
    required this.onCancel,
    required this.onUsePassword,
  });

  /// 0 hidden, 1 fully shown; already curved.
  final Animation<double> reveal;

  /// False once the stage is dismissed, while it still fades out.
  final bool interactive;

  /// A third of a landscape tablet's lock screen, where the pad stays up
  /// beside the face: nothing to cancel back to.
  final Rect? dock;
  final VoidCallback onBegin;
  final VoidCallback onCancel;
  final VoidCallback onUsePassword;

  @override
  ConsumerState<_MobileLockPinStage> createState() =>
      _MobileLockPinStageState();
}

class _MobileLockPinStageState extends ConsumerState<_MobileLockPinStage>
    with SingleTickerProviderStateMixin {
  /// Character codes, scrubbed as soon as they are sent or dropped.
  final List<int> _digits = <int>[];
  final FocusNode _keys = FocusNode(debugLabel: 'lock-pin-keys');
  late final AnimationController _shake = MotionController(
    vsync: this,
    duration: Motion.scaled(_pinShakeDuration),
  );
  late final Animation<Offset> _shakeOffset = _shake.drive(
    const _PinShakeOffset(),
  );
  late final Animation<Offset> _rise = widget.reveal.drive(_pinStageRise);

  /// The app a tapped notification opens after unlocking; kept while the
  /// stage fades out.
  String? _opens;

  /// Dots shown filled; stays full while deniald checks a submitted PIN.
  int _filled = 0;
  bool _submitted = false;
  bool _pendingSubmit = false;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _focusKeys();
  }

  @override
  void didUpdateWidget(covariant _MobileLockPinStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interactive && !oldWidget.interactive) _focusKeys();
  }

  /// The lock pane holds focus when the stage mounts, so `autofocus` would
  /// leave a hardware keyboard typing into the pane instead of the pad.
  void _focusKeys() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.interactive) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    _scrub();
    _keys.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _scrub() {
    _digits.fillRange(0, _digits.length, 0);
    _digits.clear();
  }

  bool _acceptsInput(AuthenticationState state) =>
      state.locked &&
      state.available &&
      !state.rateLimited &&
      !_submitted &&
      !_shake.isAnimating;

  void _press(int digit) {
    final state = ref.read(authenticationProvider);
    if (!_acceptsInput(state) || _digits.length >= state.pinLength) {
      return;
    }
    ref.read(hapticsServiceProvider).tick();
    setState(() {
      _digits.add(0x30 + digit);
      _filled = _digits.length;
      _wrong = false;
    });
    // A failed attempt ends deniald's prompt; the next digit opens another.
    if (!state.busy) {
      widget.onBegin();
    }
    if (_digits.length == state.pinLength) {
      _submit();
    }
  }

  void _delete() {
    if (_submitted || _digits.isEmpty || _shake.isAnimating) {
      return;
    }
    ref.read(hapticsServiceProvider).tick();
    setState(() {
      _digits.last = 0;
      _digits.removeLast();
      _filled = _digits.length;
    });
  }

  void _clear() {
    if (_submitted || _digits.isEmpty || _shake.isAnimating) {
      return;
    }
    ref.read(hapticsServiceProvider).tick();
    setState(() {
      _scrub();
      _filled = 0;
    });
  }

  void _submit() {
    final state = ref.read(authenticationProvider);
    final prompt = state.prompt;
    if (!state.busy || prompt == null || !prompt.isPin) {
      // The prompt is still on its way; submit as soon as it lands.
      _pendingSubmit = true;
      return;
    }
    _pendingSubmit = false;
    final pin = String.fromCharCodes(_digits);
    _scrub();
    setState(() => _submitted = true);
    ref.read(authenticationProvider.notifier).respond(pin);
  }

  void _attemptFinished(AuthenticationState state) {
    _submitted = false;
    if (!state.locked) {
      return;
    }
    if (!state.resultIsError || state.resultMessage == null) {
      // Cancelled or timed out: start over quietly.
      setState(() => _filled = 0);
      return;
    }
    setState(() => _wrong = true);
    _rejectPin(
      context: context,
      haptics: ref.read(hapticsServiceProvider),
      shake: _shake,
      settle: () {
        if (mounted) setState(() => _filled = 0);
      },
    );
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) => _handlePinKey(
    event,
    onDigit: _press,
    onDelete: _delete,
    onCancel: widget.onCancel,
  );

  @override
  Widget build(BuildContext context) {
    final authentication = ref.watch(authenticationProvider);
    ref.listen<AuthenticationState>(authenticationProvider, (previous, next) {
      if (_pendingSubmit && next.busy && (next.prompt?.isPin ?? false)) {
        _submit();
      }
      if (_submitted && (previous?.busy ?? false) && !next.busy) {
        _attemptFinished(next);
      }
    });
    final l10n = context.l10n;
    if (widget.interactive) {
      final groupKey = ref.watch(lockNotificationOpenProvider);
      final opening = groupKey == null || groupKey == mediaPlayerOpenKey
          ? null
          : ref.watch(
              desktopNotificationsProvider.select(
                (state) => state.groups
                    .where((group) => group.key == groupKey)
                    .firstOrNull
                    ?.newest
                    .notification,
              ),
            );
      final player = groupKey == mediaPlayerOpenKey
          ? ref.watch(
              mediaPlaybackProvider.select(
                (playback) => playback.value?.identity,
              ),
            )
          : null;
      final app = lockOpenApp(groupKey);
      final appName = app == null
          ? null
          : ref.watch(lockShortcutAppProvider(app)).value?.name;
      _opens = opening != null
          ? notificationAppName(opening, l10n)
          : app != null
          ? appName
          : player == null
          ? null
          : player.isEmpty
          ? l10n.mediaNowPlaying
          : player;
    }
    final opens = _opens;
    final cooldownSeconds = (authentication.cooldown.inMilliseconds / 1000)
        .ceil()
        .clamp(1, 30);
    final (message, messageColor) = authentication.rateLimited
        ? (
            l10n.lockRetryInSeconds(cooldownSeconds),
            ShellTelemetryColors.warning,
          )
        : _wrong
        ? (l10n.lockWrongPin, ShellTelemetryColors.danger)
        : !authentication.available
        ? (
            authentication.statusMessage ?? l10n.lockAuthenticationUnavailable,
            ShellMediaColors.lightForegroundSecondary,
          )
        : authentication.fingerprintAfterTyped
        ? (l10n.lockPinAfterRestart, ShellMediaColors.lightForegroundSecondary)
        : authentication.fingerprintExhausted
        ? (
            l10n.lockPinAfterFingerprints,
            ShellMediaColors.lightForegroundSecondary,
          )
        : (null, ShellMediaColors.lightForegroundSecondary);

    return _PinStageFrame(
      reveal: widget.reveal,
      interactive: widget.interactive,
      dock: widget.dock,
      rise: _rise,
      focusNode: _keys,
      onKeyEvent: _handleKey,
      icon: Icons.lock_rounded,
      title: opens == null ? l10n.lockEnterPin : l10n.lockEnterPinToOpen(opens),
      shakeOffset: _shakeOffset,
      length: authentication.pinLength.clamp(1, 12),
      filled: _filled,
      error: _wrong,
      message: message,
      messageColor: messageColor,
      enabled: _acceptsInput(authentication),
      onDigit: _press,
      trailing: (keySize) => _filled == 0 || _submitted
          ? _PinTextKey(
              size: keySize,
              label: l10n.commonCancel,
              onPressed: widget.onCancel,
            )
          : _PinIconKey(
              size: keySize,
              icon: Icons.backspace_outlined,
              label: l10n.lockPinDelete,
              onPressed: _delete,
              onLongPress: _clear,
            ),
      link: _PinLink(
        label: l10n.lockUsePassword,
        onPressed: widget.onUsePassword,
        color: ShellMediaColors.lightForegroundSecondary,
      ),
    );
  }
}

/// The same keypad for the modem's SIM PIN, which takes 4 to 8 digits, so the
/// user confirms it instead of the last digit submitting.
///
/// The SIM PIN goes to the modem only; it never authenticates the session.
class _MobileSimPinStage extends ConsumerStatefulWidget {
  const _MobileSimPinStage({
    super.key,
    required this.sim,
    required this.reveal,
    required this.interactive,
    required this.onLater,
  });

  /// The SIM this keypad unlocks.
  final MobileSimLock sim;

  /// 0 hidden, 1 fully shown; already curved.
  final Animation<double> reveal;

  /// False once the stage is dismissed, while it still fades out.
  final bool interactive;
  final VoidCallback onLater;

  @override
  ConsumerState<_MobileSimPinStage> createState() => _MobileSimPinStageState();
}

class _MobileSimPinStageState extends ConsumerState<_MobileSimPinStage>
    with SingleTickerProviderStateMixin {
  static const int _minLength = 4;
  static const int _maxLength = 8;

  /// Character codes, scrubbed as soon as they are sent or dropped.
  final List<int> _digits = <int>[];
  final FocusNode _keys = FocusNode(debugLabel: 'sim-pin-keys');
  late final AnimationController _shake = MotionController(
    vsync: this,
    duration: Motion.scaled(_pinShakeDuration),
  );
  late final Animation<Offset> _shakeOffset = _shake.drive(
    const _PinShakeOffset(),
  );
  late final Animation<Offset> _rise = widget.reveal.drive(_pinStageRise);

  /// Dots shown filled; stays full while the modem checks a submitted PIN.
  int _filled = 0;
  bool _busy = false;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _focusKeys();
  }

  @override
  void didUpdateWidget(covariant _MobileSimPinStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interactive && !oldWidget.interactive) _focusKeys();
  }

  /// The lock pane holds focus when the stage mounts, so `autofocus` would
  /// leave a hardware keyboard typing into the pane instead of the pad.
  void _focusKeys() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.interactive) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    _scrub();
    _keys.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _scrub() {
    _digits.fillRange(0, _digits.length, 0);
    _digits.clear();
  }

  bool get _acceptsInput =>
      widget.sim.pinRequired &&
      widget.sim.pinRetries != 0 &&
      !_busy &&
      !_shake.isAnimating;

  void _press(int digit) {
    if (!_acceptsInput || _digits.length >= _maxLength) {
      return;
    }
    ref.read(hapticsServiceProvider).tick();
    setState(() {
      _digits.add(0x30 + digit);
      _filled = _digits.length;
      _wrong = false;
    });
  }

  void _delete() {
    if (_busy || _digits.isEmpty || _shake.isAnimating) {
      return;
    }
    ref.read(hapticsServiceProvider).tick();
    setState(() {
      _digits.last = 0;
      _digits.removeLast();
      _filled = _digits.length;
    });
  }

  void _clear() {
    if (_busy || _digits.isEmpty || _shake.isAnimating) {
      return;
    }
    ref.read(hapticsServiceProvider).tick();
    setState(() {
      _scrub();
      _filled = 0;
    });
  }

  void _later() {
    if (_busy) {
      return;
    }
    _scrub();
    widget.onLater();
  }

  Future<void> _submit() async {
    final sim = widget.sim;
    if (!_acceptsInput || _digits.length < _minLength) {
      return;
    }
    final pin = String.fromCharCodes(_digits);
    _scrub();
    setState(() => _busy = true);
    try {
      await ref
          .read(mobileNetworkServiceProvider)
          .sendPin(sim.simPath, pin, slot: sim.slot);
    } on Object {
      if (mounted) {
        setState(() => _wrong = true);
        _rejectPin(
          context: context,
          haptics: ref.read(hapticsServiceProvider),
          shake: _shake,
          settle: () {
            if (mounted) setState(() => _filled = 0);
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) => _handlePinKey(
    event,
    onDigit: _press,
    onDelete: _delete,
    onCancel: _later,
    onSubmit: _submit,
  );

  @override
  Widget build(BuildContext context) {
    final sim = widget.sim;
    final l10n = context.l10n;
    final retries = sim.pinRetries;
    final (message, messageColor) = sim.unlockRequired == 4
        ? (l10n.simPukRequired, ShellTelemetryColors.danger)
        : !sim.pinRequired
        ? (l10n.simLocked, ShellTelemetryColors.danger)
        : retries != null
        ? (
            l10n.simPinRetries(retries),
            _wrong
                ? ShellTelemetryColors.danger
                : ShellMediaColors.lightForegroundSecondary,
          )
        : _wrong
        ? (l10n.lockWrongPin, ShellTelemetryColors.danger)
        : (null, ShellMediaColors.lightForegroundSecondary);

    return _PinStageFrame(
      reveal: widget.reveal,
      interactive: widget.interactive,
      rise: _rise,
      focusNode: _keys,
      onKeyEvent: _handleKey,
      icon: Icons.sim_card_rounded,
      title: switch (sim.slot) {
        final slot? => l10n.simPinTitleSlot(slot),
        null => l10n.simPinTitle,
      },
      shakeOffset: _shakeOffset,
      length: _filled.clamp(_minLength, _maxLength),
      filled: _filled,
      error: _wrong,
      message: message,
      messageColor: messageColor,
      enabled: _acceptsInput,
      onDigit: _press,
      leading: (keySize) => _filled >= _minLength && !_busy
          ? _PinIconKey(
              size: keySize,
              icon: Icons.check_rounded,
              label: l10n.simPinUnlock,
              onPressed: _submit,
            )
          : SizedBox.square(dimension: keySize),
      trailing: (keySize) => _busy
          ? SizedBox.square(dimension: keySize)
          : _filled == 0
          ? _PinTextKey(
              size: keySize,
              label: l10n.simPinLater,
              onPressed: _later,
            )
          : _PinIconKey(
              size: keySize,
              icon: Icons.backspace_outlined,
              label: l10n.lockPinDelete,
              onPressed: _delete,
              onLongPress: _clear,
            ),
    );
  }
}

const Duration _pinShakeDuration = Duration(milliseconds: 440);

final Animatable<Offset> _pinStageRise = Tween<Offset>(
  begin: const Offset(0, 28),
  end: Offset.zero,
);

/// A double buzz and the dots' shake, then [settle] empties them.
void _rejectPin({
  required BuildContext context,
  required HapticsService haptics,
  required AnimationController shake,
  required VoidCallback settle,
}) {
  haptics.heavyClick();
  Future<void>.delayed(const Duration(milliseconds: 110), haptics.heavyClick);
  if (MediaQuery.disableAnimationsOf(context)) {
    settle();
  } else {
    shake.forward(from: 0).whenCompleteOrCancel(settle);
  }
}

KeyEventResult _handlePinKey(
  KeyEvent event, {
  required ValueChanged<int> onDigit,
  required VoidCallback onDelete,
  required VoidCallback onCancel,
  VoidCallback? onSubmit,
}) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
    return KeyEventResult.ignored;
  }
  final key = event.logicalKey;
  final digit = _digitKeys.indexOf(key);
  final numpad = _numpadKeys.indexOf(key);
  if (digit >= 0 || numpad >= 0) {
    onDigit(digit >= 0 ? digit : numpad);
  } else if (key == LogicalKeyboardKey.backspace) {
    onDelete();
  } else if (key == LogicalKeyboardKey.escape) {
    onCancel();
  } else if (onSubmit != null &&
      (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter)) {
    onSubmit();
  } else {
    return KeyEventResult.ignored;
  }
  return KeyEventResult.handled;
}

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

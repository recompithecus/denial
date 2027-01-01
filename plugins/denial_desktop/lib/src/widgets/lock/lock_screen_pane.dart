part of 'lock_screen_layer.dart';

class _LockScreenPane extends ConsumerStatefulWidget {
  const _LockScreenPane({
    super.key,
    required this.unlockProgress,
    required this.authenticationEnabled,
    required this.desktop,
    this.ambient = kAlwaysDismissedAnimation,
    this.ambientOnly = false,
    this.fingerprintOnly = false,
    this.subjectFalloff = false,
  });

  final Animation<double> unlockProgress;
  final bool authenticationEnabled;
  final bool desktop;

  /// Only the always-on picture, over an unlocked phone.
  final bool ambientOnly;

  /// 1 while the panel shows the always-on picture: the time, the date, the
  /// wallpaper's subject and the fingerprint mark. Everything else fades
  /// with it.
  final Animation<double> ambient;

  /// The always-on picture keeps only the fingerprint mark: the time, the
  /// date and the wallpaper's subject fade with everything else.
  final bool fingerprintOnly;

  /// The always-on picture keeps the still wallpaper's subject, which melts
  /// into black below the clock. Over a moving wallpaper or with only the
  /// fingerprint mark there is no subject, so no falloff fades in or out.
  final bool subjectFalloff;

  @override
  ConsumerState<_LockScreenPane> createState() => _LockScreenPaneState();
}

class _LockScreenPaneState extends ConsumerState<_LockScreenPane>
    with TickerProviderStateMixin {
  static const double _unlockThreshold = 0.46;
  static const double _flingVelocity = 700.0;
  static const Duration _snapDuration = Duration(milliseconds: 210);
  static const Duration _revealDuration = Duration(milliseconds: 340);

  /// Mobile: the clock, notifications and swipe pill move as one face. The
  /// finger drags it, and it slides off the top while a credential is asked
  /// for. Updates move its layers only.
  final ValueNotifier<Offset> _face = ValueNotifier<Offset>(Offset.zero);
  late final Ticker _motion;
  double _motionStart = 0.0;
  double _motionTarget = 0.0;
  Duration _motionDuration = Duration.zero;
  Curve _motionCurve = Curves.linear;
  double _height = 0.0;
  bool _dragging = false;

  /// Mobile: the cards that do not fit scroll under the finger.
  final ScrollController _cards = ScrollController(keepScrollOffset: false);
  final TextEditingController _responseController = TextEditingController();

  final FocusNode _responseFocus = FocusNode(
    debugLabel: 'lock-authentication-response',
  );
  bool _authenticationVisible = false;
  int? _focusedPromptSequence;

  /// The user asked for the account password although a PIN is set.
  bool _usePassword = false;

  /// A credential switch waits for the cancelled attempt to end.
  bool _beginWhenIdle = false;

  /// Mobile: the PIN keypad or the password panel comes up as the face
  /// slides away.
  late final AnimationController _credentialReveal = MotionController(
    vsync: this,
    duration: Motion.scaled(_revealDuration),
  )..addStatusListener(_credentialRevealStatusChanged);
  late final Animation<double> _pinStageReveal = CurvedAnimation(
    parent: _credentialReveal,
    curve: const Interval(0.18, 1.0, curve: Motion.standard),
    reverseCurve: const Interval(0.0, 0.72, curve: Motion.leave),
  );
  bool _credentialShown = false;

  /// Whether the face last left for the credential, so turning the screen
  /// moves it even while the credential stays shown.
  bool _faceAway = false;

  /// Where the last double tap came down.
  Offset _doubleTapAt = Offset.zero;

  /// Which credential the reveal last showed, so a keypad keeps fading out
  /// after it is dismissed and the password panel never borrows it.
  _LockCredential _revealed = _LockCredential.password;

  /// Where that credential came up docked, so a dismissed pad fades out
  /// where it was.
  Rect? _revealedDock;

  /// The SIM the keypad is for, kept while the keypad fades out.
  MobileSimLock? _revealedSim;

  /// What deniald last heard: the reader answers only on the fingerprint
  /// face. Null until this pane has said it, and again after a new lock.
  bool? _fingerprintOffered;

  /// Shared across lock notification cards and corner shortcuts so all mobile
  /// lock glass reuses one frost capture instead of splitting the pass twice.
  final BackdropKey _lockBackdropKey = BackdropKey();

  /// Whether the panel shows the always-on picture or is fading to it. No
  /// credential shows then: one that is due, as a SIM's PIN is until it is
  /// typed or deferred, comes up as the screen wakes.
  late bool _ambientOn = widget.ambient.status.isForwardOrCompleted;

  /// The opacity of everything the always-on picture leaves out.
  late Animation<double> _ambientHidden = _resolveAmbientHidden(widget.ambient);

  static Animation<double> _resolveAmbientHidden(Animation<double> ambient) =>
      ambient == kAlwaysDismissedAnimation
      ? kAlwaysCompleteAnimation
      : ReverseAnimation(ambient);

  @override
  void initState() {
    super.initState();
    _motion = createTicker(_syncMotion);
    widget.ambient.addStatusListener(_ambientStatusChanged);
  }

  @override
  void didUpdateWidget(covariant _LockScreenPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ambient != widget.ambient) {
      oldWidget.ambient.removeStatusListener(_ambientStatusChanged);
      widget.ambient.addStatusListener(_ambientStatusChanged);
      _ambientOn = widget.ambient.status.isForwardOrCompleted;
      _ambientHidden = _resolveAmbientHidden(widget.ambient);
    }
  }

  /// The always-on picture shows the face at home: an open PIN pad or
  /// password panel closes as it starts, a SIM's keypad steps aside until the
  /// screen wakes, and scrolled cards go back once they have faded out.
  void _ambientStatusChanged(AnimationStatus status) {
    if (status.isForwardOrCompleted != _ambientOn) {
      setState(() => _ambientOn = status.isForwardOrCompleted);
    }
    if (status == AnimationStatus.forward && _authenticationVisible) {
      _cancelAuthentication();
    }
    if (status == AnimationStatus.completed) {
      _resetCards();
    }
  }

  void _resetCards() {
    if (_cards.hasClients) _cards.jumpTo(0.0);
  }

  @override
  void dispose() {
    _responseController.clear();
    _responseController.dispose();
    _responseFocus.dispose();
    widget.ambient.removeStatusListener(_ambientStatusChanged);
    _motion.dispose();
    _face.dispose();
    _cards.dispose();
    _credentialReveal.dispose();
    super.dispose();
  }

  bool _pinMode(AuthenticationState authentication) =>
      authentication.pinConfigured &&
      !_usePassword &&
      (authentication.prompt?.isPin ?? true);

  void _credentialRevealStatusChanged(AnimationStatus status) {
    if (mounted && status == AnimationStatus.dismissed) {
      setState(() {});
    }
  }

  /// Visibility is derived in build; the controller starts after the frame so
  /// status callbacks never run inside build. The face follows: off the top
  /// while a credential is shown, unless the PIN pad is docked beside it,
  /// home otherwise, from wherever it is.
  void _syncCredentialReveal(bool shown, {required bool faceAway}) {
    if (shown == _credentialShown && faceAway == _faceAway) {
      return;
    }
    _credentialShown = shown;
    _faceAway = faceAway;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || shown != _credentialShown || faceAway != _faceAway) {
        return;
      }
      final target = faceAway && !widget.desktop ? -_height : 0.0;
      if (MediaQuery.disableAnimationsOf(context)) {
        _credentialReveal.value = shown ? 1.0 : 0.0;
        _motion.stop();
        _face.value = Offset(0.0, target);
        return;
      }
      if (shown) {
        _credentialReveal.forward();
      } else {
        _credentialReveal.reverse();
      }
      if (!_dragging) {
        _animateFaceTo(
          target,
          curve: faceAway ? Motion.standard : Motion.standard,
        );
      }
    });
  }

  /// Sent after the frame, so build stays free of platform messages.
  void _syncFingerprintOffer(bool offered) {
    if (offered == _fingerprintOffered) {
      return;
    }
    _fingerprintOffered = offered;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && offered == _fingerprintOffered) {
        ref.read(authenticationProvider.notifier).offerFingerprint(offered);
      }
    });
  }

  void _beginIfIdle(AuthenticationState authentication) {
    if (!_beginWhenIdle ||
        authentication.busy ||
        authentication.rateLimited ||
        !authentication.locked ||
        !authentication.available) {
      return;
    }
    _beginWhenIdle = false;
    ref.read(authenticationProvider.notifier).begin(password: _usePassword);
  }

  void _switchCredential({required bool password}) {
    _responseController.clear();
    setState(() {
      _usePassword = password;
      _beginWhenIdle = true;
      _authenticationVisible = true;
    });
    final authentication = ref.read(authenticationProvider);
    if (authentication.busy) {
      ref.read(authenticationProvider.notifier).cancel();
    } else {
      _beginIfIdle(authentication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authentication = ref.watch(authenticationProvider);
    if (widget.authenticationEnabled) {
      ref.listen<AuthenticationState>(authenticationProvider, (previous, next) {
        // deniald opens every new lock on the fingerprint face; the rebuild
        // this change causes tells it again what the pane shows.
        if (next.locked && !(previous?.locked ?? false)) {
          _fingerprintOffered = null;
          _resetCards();
        }
        // After too many wrong fingers a touch opens the PIN entry.
        if (previous != null &&
            next.fingerprintPinRequests != previous.fingerprintPinRequests) {
          _showAuthentication();
        }
        _beginIfIdle(next);
      });
      // A call swiped aside leaves for the PIN as the face does. The desk
      // beside a phone keeps its window over it.
      ref.listen<bool>(overLockAsideProvider, (_, aside) {
        if (aside && ShellPart.of(context) != ShellPart.desk) {
          _showAuthentication();
        }
      });
    }
    // A pending SIM PIN comes first and needs no swipe.
    final simLock = widget.authenticationEnabled
        ? ref.watch(pendingSimLockProvider)
        : null;
    final simPending = simLock != null;
    if (simPending) _revealedSim = simLock;
    if (widget.authenticationEnabled) {
      ref.listen<bool>(simPinPendingProvider, (_, pending) {
        if (pending) {
          _cancelAuthentication();
        } else {
          ref.read(overLockAsideProvider.notifier).bringBack();
        }
      });
    }
    final pinMode = widget.authenticationEnabled && _pinMode(authentication);
    // A landscape tablet lock keeps a third for the PIN pad, on the side the
    // user chose: the clock and notifications stay in the rest. It opens by
    // a swipe too; the pad then comes up in its third and the face comes
    // back home instead of sliding away.
    final padReserved =
        !widget.desktop &&
        pinMode &&
        !simPending &&
        _MobileFace.isTablet(MediaQuery.sizeOf(context));
    final docked = padReserved && _authenticationVisible;
    // Mobile follows the user: a cancelled attempt that deniald has not
    // closed yet must not hold the keypad up or block the next swipe.
    final credentialDue =
        simPending ||
        (!widget.desktop &&
            widget.authenticationEnabled &&
            _authenticationVisible);
    final credentialShown = credentialDue && !_ambientOn;
    if (credentialShown) {
      _revealed = simPending
          ? _LockCredential.sim
          : pinMode
          ? _LockCredential.pin
          : _LockCredential.password;
    }
    _syncCredentialReveal(
      credentialShown,
      faceAway: credentialShown && !docked,
    );
    if (widget.authenticationEnabled) {
      // Beside a docked pad the finger works until a PIN attempt starts.
      _syncFingerprintOffer(docked ? !authentication.busy : !credentialDue);
    }
    final lockSettings = ref.watch(
      shellSettingsProvider.select((settings) => settings.lockScreen),
    );
    final showClockBattery =
        lockSettings.showSystemStatus && lockSettings.showClockBattery;
    final swipePillHidden = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.appearance.hideGesturePills,
      ),
    );
    if (widget.authenticationEnabled &&
        authentication.prompt?.sequence != _focusedPromptSequence) {
      _focusedPromptSequence = authentication.prompt?.sequence;
      _responseController.clear();
      // The response field exists on the desktop and for a mobile password;
      // a mobile PIN is typed into the pad, which takes its own focus.
      if ((authentication.prompt?.requiresResponse ?? false) &&
          (widget.desktop || !pinMode)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && (_authenticationVisible || authentication.busy)) {
            _responseFocus.requestFocus();
          }
        });
      }
    }

    final look = context.shellTokens.lock;
    final statusRow = _LockStatusIcons.place(context, ref);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _height = size.height;
        final text =
            widget.desktop || (look.centredFace == null && !look.dateFromRole)
            ? null
            : _FaceText.of(context, look, statusRow);
        final face = _MobileFace.of(
          size,
          lockSettings,
          padReserved: padReserved,
          look: look,
          text: text,
        );
        if (credentialShown) _revealedDock = docked ? face.pad : null;
        // Mobile opens only by swiping up; a stray touch leaves the clock,
        // and a double tap turns the screen off, as on home.
        // The face can be caught again while it is still sliding home.
        final allowsSwipe =
            widget.authenticationEnabled && !widget.desktop && !credentialDue;
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        // The time and the date leave with the rest when the always-on
        // picture keeps only the fingerprint mark.
        final clockAmbient = widget.fingerprintOnly
            ? _ambientHidden
            : kAlwaysCompleteAnimation;
        final revealed = credentialShown || _credentialReveal.value > 0.0
            ? _revealed
            : null;

        final content = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.authenticationEnabled && widget.desktop
              ? _showAuthentication
              : null,
          // Beside a docked pad only the face's background blanks: two
          // quick digits are not a double tap.
          onDoubleTapDown: docked
              ? (details) => _doubleTapAt = details.localPosition
              : null,
          onDoubleTap: allowsSwipe
              ? _blankDisplays
              : docked
              ? () {
                  if (!face.pad!.contains(_doubleTapAt)) _blankDisplays();
                }
              : null,
          onPanStart: allowsSwipe ? (_) => _beginGesture() : null,
          onPanUpdate: allowsSwipe
              ? (details) => _updateGesture(details.delta, size.height)
              : null,
          onPanCancel: allowsSwipe ? _cancelGesture : null,
          onPanEnd: allowsSwipe
              ? (details) => _finishGesture(
                  size.height,
                  details.velocity.pixelsPerSecond.dy,
                )
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CompositedTranslation(
                translation: _face,
                devicePixelRatio: devicePixelRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Black behind the date and time, under them.
                    if (!widget.desktop && look.faceScrim > 0)
                      _AmbientHidden(
                        opacity: _ambientHidden,
                        child: _LockFaceScrim(
                          face: face,
                          alpha: look.faceScrim,
                        ),
                      ),
                    _AmbientHidden(
                      opacity: clockAmbient,
                      child: widget.desktop
                          ? _LiveLockClockBlock.desktop(
                              style: lockSettings.clockStyle,
                              scale: lockSettings.clockScale,
                              scaleAlignment: face.scaleAlignment,
                              showBattery: showClockBattery,
                            )
                          : _LiveLockClockBlock.face(
                              face,
                              text,
                              tablet: face.tablet,
                              style: lockSettings.clockStyle,
                              showBattery: showClockBattery,
                              parts: const {HomeClockPart.time},
                            ),
                    ),
                  ],
                ),
              ),
              // The subject stays put while the clock slides behind it. Only
              // the wallpaper's always-on picture keeps it.
              if (!widget.desktop &&
                  (widget.authenticationEnabled || widget.ambientOnly))
                _AmbientHidden(
                  opacity: widget.subjectFalloff
                      ? kAlwaysCompleteAnimation
                      : _ambientHidden,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _LockDepthForeground(
                        ambient: widget.subjectFalloff
                            ? widget.ambient
                            : kAlwaysDismissedAnimation,
                      ),
                      if (widget.subjectFalloff)
                        CustomPaint(
                          painter: _AmbientFalloffPainter(
                            ambient: widget.ambient,
                            clockBottom: face.clockBottom,
                          ),
                        ),
                    ],
                  ),
                ),
              // The status icons stay put like a status bar while the face
              // slides.
              if (lockSettings.showSystemStatus)
                _AmbientHidden(
                  opacity: _ambientHidden,
                  child: _LiveLockStatusIcons(desktop: widget.desktop),
                ),
              CompositedTranslation(
                translation: _face,
                devicePixelRatio: devicePixelRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!widget.desktop) ...[
                      _AmbientHidden(
                        opacity: clockAmbient,
                        child: _LiveLockClockBlock.face(
                          face,
                          text,
                          tablet: face.tablet,
                          style: lockSettings.clockStyle,
                          showBattery: showClockBattery,
                          // The phone is dark but the desk keeps the session.
                          caption: widget.ambientOnly
                              ? context.l10n.lockDesktopModeEnabled
                              : null,
                          parts: const {HomeClockPart.date},
                        ),
                      ),
                      _AmbientHidden(
                        opacity: _ambientHidden,
                        child: _LiveLockClockBlock.face(
                          face,
                          text,
                          tablet: face.tablet,
                          style: lockSettings.clockStyle,
                          showBattery: showClockBattery,
                          parts: const {HomeClockPart.status},
                        ),
                      ),
                    ],
                    if (!widget.desktop && widget.authenticationEnabled) ...[
                      WindowBackdropMotion(
                        motion: _face,
                        child: BackdropGroup(
                          backdropKey: _lockBackdropKey,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // The cards fade their glass and content apart: in
                              // a snapshot their blur would have nothing behind
                              // it.
                              _LockNotifications(
                                face: face,
                                scroll: _cards,
                                fade: _ambientHidden,
                                onOpen: _openAfterUnlock,
                              ),
                              // Their glass fades by itself, as the cards' does.
                              _LockShortcuts(
                                area: face.area,
                                fade: _ambientHidden,
                                onOpenApp: (entry) =>
                                    _openAfterUnlock(lockOpenAppKey(entry)),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // The docked pad shows its own lock.
                      if (!docked)
                        _AmbientHidden(
                          opacity: _ambientHidden,
                          child: _LockGlyph(
                            area: face.area,
                            statusRow: statusRow,
                          ),
                        ),
                    ],
                    if (widget.authenticationEnabled)
                      _AmbientHidden(
                        opacity: _ambientHidden,
                        child: _LockPluginWidgets(phone: !widget.desktop),
                      ),
                    if (widget.desktop &&
                        widget.authenticationEnabled &&
                        !simPending &&
                        !_authenticationVisible &&
                        !authentication.busy &&
                        authentication.resultMessage == null)
                      ShellTrustedControls(
                        child: _DesktopUnlockPrompt(
                          onBegin: _showAuthentication,
                        ),
                      ),
                  ],
                ),
              ),
              // The swipe pill stays put and fades as the face moves away.
              // The shell draws the fingerprint mark (FingerprintMark).
              if (!widget.desktop &&
                  widget.authenticationEnabled &&
                  !docked &&
                  !swipePillHidden) ...[
                _AmbientHidden(
                  opacity: _ambientHidden,
                  child: _LockSwipePill(
                    face: _face,
                    fadeDistance: _dragDistance(size.height) * _unlockThreshold,
                    area: face.area,
                  ),
                ),
              ],
              if (widget.authenticationEnabled &&
                  !simPending &&
                  (widget.desktop
                      ? _authenticationVisible ||
                            authentication.busy ||
                            authentication.resultMessage != null
                      : credentialShown && !pinMode))
                ShellTrustedControls(
                  child: _LockAuthenticationPanel(
                    desktop: widget.desktop,
                    state: authentication,
                    controller: _responseController,
                    focusNode: _responseFocus,
                    onSubmit: _submitResponse,
                    onBegin: () => ref
                        .read(authenticationProvider.notifier)
                        .begin(password: _usePassword),
                    onCancel: _cancelAuthentication,
                    onSwitchCredential: authentication.pinConfigured
                        ? () => _switchCredential(password: pinMode)
                        : null,
                    usingPin: pinMode,
                  ),
                ),
              if ((revealed, _revealedSim) case (
                _LockCredential.sim,
                final sim?,
              ))
                ShellTrustedControls(
                  // A keypad of its own for each SIM: nothing typed for one
                  // goes to the other.
                  key: ValueKey<String>('mobile-sim-pin-stage-${sim.slot}'),
                  child: _MobileSimPinStage(
                    sim: sim,
                    reveal: _pinStageReveal,
                    interactive: credentialShown,
                    onLater: () =>
                        ref.read(simPinDeferralProvider.notifier).defer(sim),
                  ),
                ),
              if (revealed == _LockCredential.pin)
                _AmbientHidden(
                  opacity: _revealedDock != null
                      ? _ambientHidden
                      : kAlwaysCompleteAnimation,
                  child: ShellTrustedControls(
                    child: _MobileLockPinStage(
                      key: const ValueKey<String>('mobile-lock-pin-stage'),
                      reveal: _pinStageReveal,
                      interactive: credentialShown,
                      dock: _revealedDock,
                      onBegin: () =>
                          ref.read(authenticationProvider.notifier).begin(),
                      onCancel: _cancelAuthentication,
                      onUsePassword: () => _switchCredential(password: true),
                    ),
                  ),
                ),
              if (widget.authenticationEnabled)
                ShellTrustedControls(
                  child: _LockFingerprintFeedback(
                    // The keypad says it itself.
                    visible:
                        authentication.fingerprintRejected &&
                        !(authentication.fingerprintExhausted && credentialDue),
                    exhausted: authentication.fingerprintExhausted,
                    pad: switch (revealed) {
                      _LockCredential.pin ||
                      _LockCredential.sim => _revealedDock?.size ?? size,
                      _ => null,
                    },
                  ),
                ),
            ],
          ),
        );
        if (!widget.authenticationEnabled) {
          return content;
        }
        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape):
                _cancelAuthentication,
          },
          child: Focus(
            autofocus: true,
            onKeyEvent: _openOnEnter,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: context.l10n.lockScreenSemanticsLabel,
              child: content,
            ),
          ),
        );
      },
    );
  }

  double _dragDistance(double height) {
    return math.max(240.0, math.min(380.0, height * 0.34));
  }

  void _blankDisplays() => ref.read(denialBridgeProvider).requestDpmsOff();

  void _beginGesture() {
    if (widget.unlockProgress.value > 0.0) {
      return;
    }

    _motion.stop();
    _dragging = true;
  }

  void _updateGesture(Offset delta, double height) {
    if (!_dragging || widget.unlockProgress.value > 0.0) {
      return;
    }

    _face.value = Offset(
      0.0,
      (_face.value.dy + delta.dy).clamp(-height, 0.0).toDouble(),
    );
  }

  void _finishGesture(double height, double velocity) {
    if (!_dragging || widget.unlockProgress.value > 0.0) {
      return;
    }

    _dragging = false;
    final progress = (-_face.value.dy / _dragDistance(height))
        .clamp(0.0, 1.0)
        .toDouble();
    if (velocity <= -_flingVelocity ||
        (progress >= _unlockThreshold && velocity < _flingVelocity)) {
      // The face carries on off the top as the credential comes up.
      _showAuthentication();
      return;
    }

    _animateFaceTo(0.0, curve: Motion.standard);
  }

  /// Enter opens the prompt. In the response field it is left unhandled:
  /// deniald submits only a key the shell did not take, so taking it here
  /// would swallow the field's Enter, the keyboard's included.
  KeyEventResult _openOnEnter(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        _responseFocus.hasFocus) {
      return KeyEventResult.ignored;
    }
    _showAuthentication();
    return KeyEventResult.handled;
  }

  void _showAuthentication() {
    if (!widget.authenticationEnabled ||
        widget.unlockProgress.value > 0.0 ||
        ref.read(simPinPendingProvider)) {
      return;
    }
    final opening = !_authenticationVisible;
    if (opening) {
      setState(() => _authenticationVisible = true);
    }
    final authentication = ref.read(authenticationProvider);
    // A tap outside the field unfocuses it; the next tap or Enter on the lock
    // screen gives the open prompt the keyboard back.
    if (!opening &&
        (authentication.prompt?.requiresResponse ?? false) &&
        (widget.desktop || !_pinMode(authentication))) {
      _responseFocus.requestFocus();
    }
    if (authentication.busy) {
      // On mobile a cancelled attempt may still be closing; open a new one
      // after it.
      if (opening && !widget.desktop) _beginWhenIdle = true;
    } else if (authentication.locked &&
        authentication.available &&
        !authentication.rateLimited) {
      ref.read(authenticationProvider.notifier).begin(password: _usePassword);
    }
  }

  /// A tapped notification, or the app of a button, opens once the session
  /// unlocks; the face leaves for the PIN as on a swipe.
  void _openAfterUnlock(String key) {
    if (widget.unlockProgress.value > 0.0) return;
    ref.read(lockNotificationOpenProvider.notifier).request(key);
    _showAuthentication();
  }

  void _submitResponse() {
    final prompt = ref.read(authenticationProvider).prompt;
    if (prompt == null || !prompt.requiresResponse) {
      _showAuthentication();
      return;
    }
    final response = _responseController.text;
    _responseController.clear();
    ref.read(authenticationProvider.notifier).respond(response);
  }

  void _cancelAuthentication() {
    ref.read(lockNotificationOpenProvider.notifier).clear();
    ref.read(overLockAsideProvider.notifier).bringBack();
    _responseController.clear();
    _responseFocus.unfocus();
    _beginWhenIdle = false;
    final authentication = ref.read(authenticationProvider);
    if (authentication.busy) {
      ref.read(authenticationProvider.notifier).cancel();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _authenticationVisible = false;
      // The next open prefers the PIN again.
      _usePassword = false;
    });
  }

  void _cancelGesture() {
    if (!_dragging || widget.unlockProgress.value > 0.0) {
      return;
    }

    _dragging = false;
    _animateFaceTo(0.0, curve: Motion.standard);
  }

  /// Takes as long as the distance needs: a face released near the top
  /// leaves as quickly as one pushed from home.
  void _animateFaceTo(double target, {required Curve curve}) {
    _motion.stop();
    final distance = (target - _face.value.dy).abs();
    if (distance < 0.5) {
      _face.value = Offset(0.0, target);
      return;
    }
    final fraction = _height > 0.0 ? (distance / _height).clamp(0.0, 1.0) : 1.0;
    _motionStart = _face.value.dy;
    _motionTarget = target;
    _motionDuration = Duration(
      microseconds: math
          .max(
            _snapDuration.inMicroseconds * 0.6,
            _revealDuration.inMicroseconds * fraction,
          )
          .round(),
    );
    _motionCurve = curve;
    _motion.start();
  }

  void _syncMotion(Duration elapsed) {
    final durationMicros = _motionDuration.inMicroseconds;
    final progress = durationMicros <= 0
        ? 1.0
        : (elapsed.inMicroseconds / durationMicros).clamp(0.0, 1.0).toDouble();
    final eased = _motionCurve.transform(progress);
    _face.value = Offset(
      0.0,
      _motionStart + (_motionTarget - _motionStart) * eased,
    );
    if (progress >= 1.0) {
      _motion.stop();
    }
  }
}

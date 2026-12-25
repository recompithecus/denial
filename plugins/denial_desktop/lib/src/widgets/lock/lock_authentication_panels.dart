part of 'lock_screen_layer.dart';

class _LockAuthenticationPanel extends StatelessWidget {
  const _LockAuthenticationPanel({
    required this.desktop,
    required this.state,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.onBegin,
    required this.onCancel,
    required this.onSwitchCredential,
    required this.usingPin,
  });

  final bool desktop;
  final AuthenticationState state;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final VoidCallback onBegin;
  final VoidCallback onCancel;

  /// Offered only when a PIN is set: switches between PIN and password.
  final VoidCallback? onSwitchCredential;
  final bool usingPin;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prompt = state.prompt;
    final pin = prompt?.isPin ?? false;
    final message =
        state.resultMessage ??
        state.statusMessage ??
        (pin ? l10n.lockEnterPin : prompt?.message) ??
        (state.busy ? l10n.lockWaitingForAuthentication : null);
    final error =
        state.resultIsError || prompt?.style == AuthenticationPromptStyle.error;
    final canRespond =
        state.available && state.busy && (prompt?.requiresResponse ?? false);
    final canBegin =
        state.available && state.locked && !state.busy && !state.rateLimited;
    final cooldownSeconds = (state.cooldown.inMilliseconds / 1000).ceil().clamp(
      1,
      30,
    );
    final theme = ShellTheme.of(context);
    final accent = theme.accentPalette;
    final size = MediaQuery.sizeOf(context);

    if (!desktop) {
      return _MobileLockAuthenticationPanel(
        state: state,
        controller: controller,
        focusNode: focusNode,
        onSubmit: onSubmit,
        onBegin: onBegin,
        onCancel: onCancel,
        onUsePin: onSwitchCredential,
      );
    }

    return Positioned.fill(
      child: SafeArea(
        minimum: desktop
            ? EdgeInsets.fromLTRB(24, 24, math.max(32.0, size.width * 0.06), 24)
            : const EdgeInsets.fromLTRB(16, 16, 16, 30),
        child: Align(
          alignment: desktop ? Alignment.centerRight : Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: desktop ? math.min(460.0, size.width * 0.42) : 520,
              maxHeight: math.max(220.0, size.height * (desktop ? 0.86 : 0.72)),
            ),
            child: DecoratedBox(
              key: const ValueKey<String>('desktop-lock-authentication-panel'),
              decoration: _desktopLockPanelDecoration(
                theme: theme,
                accent: accent,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: FocusTraversalGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ShellGlyphPlate(
                            size: 42,
                            glyph: 21,
                            icon: Icons.lock_outline_rounded,
                            fill: accent.subtle,
                            ink: context.shellTheme.tint,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.lockUnlockDenial,
                                  style: context.textRoles.statusClock.copyWith(
                                    fontSize: 20,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  state.available
                                      ? l10n.lockPamVerified
                                      : l10n.lockAuthenticationUnavailable,
                                  style: ShellText.base.copyWith(
                                    color: context.shellColors.textTertiary,
                                    fontSize: 11.5,
                                    fontWeight: context.textWeight(
                                      FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (message != null && message.isNotEmpty) ...[
                        const SizedBox(height: 15),
                        Semantics(
                          liveRegion: true,
                          label: message,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: error
                                  ? context.shellColors.performanceBad
                                        .withValues(alpha: 0.14)
                                  : accent.subtle,
                              borderRadius: context.shellTheme.borderRadius(14),
                              border: error
                                  ? Border.all(
                                      color: context.shellColors.performanceBad
                                          .withValues(alpha: 0.40),
                                    )
                                  : context.shellTheme.flowBorder(
                                      own: accent.outline,
                                    ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              child: Text(
                                message,
                                style: ShellText.base.copyWith(
                                  color: error
                                      ? theme.badOnTint(
                                          0.14,
                                          theme.panelColor(
                                            theme.colors.panelBackground,
                                          ),
                                        )
                                      : theme.inkOn(
                                          theme.colors.textSecondary,
                                          [
                                            theme.panelColor(
                                              theme.colors.panelBackground,
                                            ),
                                            accent.subtle,
                                          ],
                                        ),
                                  fontSize: 13,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (state.rateLimited) ...[
                        const SizedBox(height: 10),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n.lockRetryInSeconds(cooldownSeconds),
                            textAlign: TextAlign.center,
                            style: ShellText.base.copyWith(
                              color: context.shellColors.performanceWarning,
                              fontSize: 12,
                              fontWeight: context.textWeight(FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                      if (canRespond) ...[
                        const SizedBox(height: 14),
                        Semantics(
                          label: pin
                              ? l10n.lockPinObscured
                              : prompt!.obscure
                              ? l10n.lockPasswordObscured
                              : l10n.lockAuthenticationResponse,
                          textField: true,
                          obscured: prompt!.obscure,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: context.shellColors.surfaceContainerHigh,
                              borderRadius: context.shellTheme.borderRadius(16),
                              border: context.shellTheme.flowBorder(
                                focused: focusNode.hasFocus,
                                own: context.shellColors.hairline,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: KeyboardOnTap(
                                focusNode: focusNode,
                                child: EditableText(
                                  controller: controller,
                                  focusNode: focusNode,
                                  style: context.shellTheme.text.base.copyWith(
                                    fontSize: 16,
                                    letterSpacing: pin
                                        ? 6
                                        : prompt.obscure
                                        ? 2.5
                                        : 0,
                                  ),
                                  cursorColor: context.shellTheme.caret,
                                  backgroundCursorColor:
                                      context.shellColors.textTertiary,
                                  selectionColor: theme.selectionOn(
                                    accent.selection,
                                    ink: theme.colors.textPrimary,
                                    field: Color.alphaBlend(
                                      theme.colors.surfaceContainerHigh,
                                      theme.colors.panelBackground,
                                    ),
                                  ),
                                  obscureText: prompt.obscure,
                                  obscuringCharacter: '•',
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  enableInteractiveSelection: false,
                                  keyboardType: pin
                                      ? TextInputType.number
                                      : TextInputType.visiblePassword,
                                  textInputAction: TextInputAction.done,
                                  inputFormatters: _responseFormatters(
                                    pin: pin,
                                    pinLength: state.pinLength,
                                  ),
                                  // The last PIN digit submits, as on mobile.
                                  onChanged: pin
                                      ? (text) {
                                          if (text.length == state.pinLength) {
                                            onSubmit();
                                          }
                                        }
                                      : null,
                                  onSubmitted: (_) => onSubmit(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: _LockActionButton(
                              label: l10n.commonCancel,
                              icon: Icons.close_rounded,
                              onPressed: onCancel,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _LockActionButton(
                              label: canRespond
                                  ? l10n.lockUnlock
                                  : state.busy
                                  ? l10n.lockAuthenticating
                                  : state.rateLimited
                                  ? l10n.lockPleaseWait
                                  : l10n.lockTryAgain,
                              icon: Icons.arrow_forward_rounded,
                              primary: true,
                              enabled: canRespond || canBegin,
                              onPressed: canRespond ? onSubmit : onBegin,
                            ),
                          ),
                        ],
                      ),
                      if (onSwitchCredential case final onSwitch?) ...[
                        const SizedBox(height: 6),
                        Center(
                          child: _PinLink(
                            label: usingPin
                                ? l10n.lockUsePassword
                                : l10n.lockUsePin,
                            onPressed: onSwitch,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

List<TextInputFormatter> _responseFormatters({
  required bool pin,
  required int pinLength,
}) => pin
    ? [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(pinLength > 0 ? pinLength : 12),
      ]
    : [LengthLimitingTextInputFormatter(1024)];

class _MobileLockAuthenticationPanel extends StatelessWidget {
  const _MobileLockAuthenticationPanel({
    required this.state,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.onBegin,
    required this.onCancel,
    required this.onUsePin,
  });

  final AuthenticationState state;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final VoidCallback onBegin;
  final VoidCallback onCancel;

  /// Offered when a PIN is set; this panel only ever asks for the password.
  final VoidCallback? onUsePin;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prompt = state.prompt;
    final error =
        state.resultIsError || prompt?.style == AuthenticationPromptStyle.error;
    final canRespond =
        state.available && state.busy && (prompt?.requiresResponse ?? false);
    final canBegin =
        state.available && state.locked && !state.busy && !state.rateLimited;
    final promptLabel = prompt?.message.trim();
    final message =
        state.resultMessage ??
        state.statusMessage ??
        (error ? promptLabel : null) ??
        (!canRespond && state.busy ? l10n.lockWaitingForAuthentication : null);
    final cooldownSeconds = (state.cooldown.inMilliseconds / 1000).ceil().clamp(
      1,
      30,
    );
    final accent = ShellTheme.of(context).accentPalette;
    final size = MediaQuery.sizeOf(context);

    return Positioned.fill(
      // The card sits at the bottom, where the keyboard slides in: it rides
      // above the keys while they are up.
      child: KeyboardRide(
        clearance: math.max(MediaQuery.paddingOf(context).bottom, 22),
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 480,
                maxHeight: math.max(210.0, size.height * 0.58),
              ),
              child: ShellFloating(
                borderRadius: _sheetCorners(context),
                child: DecoratedBox(
                  key: const ValueKey<String>(
                    'mobile-lock-authentication-panel',
                  ),
                  decoration: BoxDecoration(
                    color: context.shellTheme.veiled(
                      context.shellColors.surfaceContainerLow,
                    ),
                    borderRadius: _sheetCorners(context),
                    border: context.floatingBorder,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                    child: FocusTraversalGroup(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.lockUnlockDenial,
                                  style: ShellText.base.copyWith(
                                    fontSize: 23,
                                    height: 1.1,
                                    fontWeight: context.nameWeight(
                                      FontWeight.w600,
                                    ),
                                    letterSpacing: -0.35,
                                  ),
                                ),
                              ),
                              _MobileLockCancelButton(
                                label: l10n.commonCancel,
                                onPressed: onCancel,
                              ),
                            ],
                          ),
                          if (!state.available) ...[
                            const SizedBox(height: 7),
                            Text(
                              l10n.lockAuthenticationUnavailable,
                              style: ShellText.base.copyWith(
                                color: context.shellColors.textTertiary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          if (message != null && message.isNotEmpty) ...[
                            const SizedBox(height: 13),
                            Semantics(
                              liveRegion: true,
                              label: message,
                              child: Text(
                                message,
                                style: ShellText.base.copyWith(
                                  color: error
                                      ? shellInkOn(
                                          context.shellColors.performanceBad,
                                          [
                                            context
                                                .shellColors
                                                .surfaceContainerLow,
                                          ],
                                        )
                                      : context.shellColors.textSecondary,
                                  fontSize: 13,
                                  height: 1.3,
                                  fontWeight: error
                                      ? context.textWeight(FontWeight.w600)
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                          if (state.rateLimited) ...[
                            const SizedBox(height: 10),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                l10n.lockRetryInSeconds(cooldownSeconds),
                                style: ShellText.base.copyWith(
                                  color: context.shellColors.performanceWarning,
                                  fontSize: 12,
                                  fontWeight: context.textWeight(
                                    FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (canRespond) ...[
                            const SizedBox(height: 16),
                            Text(
                              (promptLabel == null ||
                                      promptLabel.isEmpty ||
                                      error)
                                  ? l10n.lockAuthenticationResponse
                                  : promptLabel,
                              style: ShellText.base.copyWith(
                                color: context.shellColors.textSecondary,
                                fontSize: 12,
                                fontWeight: context.textWeight(FontWeight.w600),
                              ),
                            ),
                            const SizedBox(height: 7),
                            Semantics(
                              label: prompt!.obscure
                                  ? l10n.lockPasswordObscured
                                  : l10n.lockAuthenticationResponse,
                              textField: true,
                              obscured: prompt.obscure,
                              child: TextFieldTapRegion(
                                child: AnimatedBuilder(
                                  animation: focusNode,
                                  builder: (context, child) => DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: _fieldFill(context),
                                      borderRadius: context.shellTheme
                                          .borderRadius(14),
                                      border: context.shellTheme.flowBorder(
                                        focused: focusNode.hasFocus,
                                        own: context.shellColors.hairline,
                                      ),
                                    ),
                                    child: child,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      15,
                                      5,
                                      6,
                                      5,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: KeyboardOnTap(
                                            focusNode: focusNode,
                                            child: EditableText(
                                              key: const ValueKey<String>(
                                                'lock-authentication-field',
                                              ),
                                              controller: controller,
                                              focusNode: focusNode,
                                              style: context
                                                  .shellTheme
                                                  .text
                                                  .base
                                                  .copyWith(
                                                    color: _fieldInk(
                                                      context,
                                                      context
                                                          .shellColors
                                                          .textPrimary,
                                                    ),
                                                    fontSize: 17,
                                                    letterSpacing:
                                                        prompt.obscure
                                                        ? 2.2
                                                        : 0,
                                                  ),
                                              cursorColor: _fieldInk(
                                                context,
                                                context.shellTheme.caret,
                                              ),
                                              backgroundCursorColor: context
                                                  .shellColors
                                                  .textTertiary,
                                              selectionColor: context.shellTheme
                                                  .selectionOn(
                                                    accent.selection,
                                                    ink: _fieldInk(
                                                      context,
                                                      context
                                                          .shellColors
                                                          .textPrimary,
                                                    ),
                                                    field: Color.alphaBlend(
                                                      _fieldFill(context),
                                                      context
                                                          .shellColors
                                                          .surfaceContainerLow,
                                                    ),
                                                  ),
                                              obscureText: prompt.obscure,
                                              obscuringCharacter: '•',
                                              autocorrect: false,
                                              enableSuggestions: false,
                                              enableInteractiveSelection: false,
                                              keyboardType:
                                                  TextInputType.visiblePassword,
                                              textInputAction:
                                                  TextInputAction.done,
                                              inputFormatters: [
                                                LengthLimitingTextInputFormatter(
                                                  1024,
                                                ),
                                              ],
                                              onSubmitted: (_) => onSubmit(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _MobileLockSubmitButton(
                                          label: l10n.lockUnlock,
                                          onPressed: onSubmit,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 16),
                            _MobileLockPrimaryButton(
                              label: state.busy
                                  ? l10n.lockAuthenticating
                                  : state.rateLimited
                                  ? l10n.lockPleaseWait
                                  : l10n.lockTryAgain,
                              enabled: canBegin,
                              onPressed: onBegin,
                            ),
                          ],
                          if (onUsePin case final onUsePin?) ...[
                            const SizedBox(height: 8),
                            Center(
                              child: _PinLink(
                                label: l10n.lockUsePin,
                                onPressed: onUsePin,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The corners of the sheet a phone asks for a password on.
BorderRadius _sheetCorners(BuildContext context) =>
    context.shellTheme.borderRadius(24);

/// Independent feedback also appears before the password panel is opened.
/// It stays on the screen, and above the PIN pad while one is up.
class _LockFingerprintFeedback extends StatelessWidget {
  const _LockFingerprintFeedback({
    required this.visible,
    required this.exhausted,
    required this.pad,
  });

  final bool visible;

  /// That finger was one too many: the PIN is next.
  final bool exhausted;

  /// The size of the stage a PIN pad shows in, and null without one.
  final Size? pad;

  /// Under this much room a hint could not be read: it does not show.
  static const double _leastRoom = 24;

  @override
  Widget build(BuildContext context) {
    final pad = this.pad;
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inset = MediaQuery.paddingOf(context);
            final foot = pad == null
                ? constraints.maxHeight
                : _padTop(context, Size(pad.width, constraints.maxHeight));
            final hintTop = context.shellTokens.lock.hintTop;
            final top =
                inset.top +
                math.min(hintTop, constraints.maxHeight - inset.top - 120);
            final room = foot - top;
            if (room < _leastRoom) return const SizedBox.shrink();
            return Padding(
              padding: EdgeInsets.fromLTRB(
                24 + inset.left,
                top,
                24 + inset.right,
                constraints.maxHeight - foot,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: _PinShrink(
                  width: math.max(
                    0,
                    constraints.maxWidth - 48 - inset.horizontal,
                  ),
                  child: _hint(context),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// The top of the pad in a [stage], as high as it can be.
  static double _padTop(BuildContext context, Size stage) {
    final fit = _PinFit.of(context, stage, docked: false, link: true);
    final label = context.l10n.lockUsePassword;
    return fit.padTop(
      stage.height,
      _PinLink.heightOf(context, label, fit.width),
    );
  }

  Widget _hint(BuildContext context) {
    final colors = context.shellColors;
    final look = context.shellTokens.lock;
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : look.hintFade,
      child: visible
          ? Semantics(
              key: const ValueKey('fingerprint-rejected'),
              liveRegion: true,
              child: Container(
                constraints: BoxConstraints(maxWidth: look.hintMaxWidth),
                padding: look.hintPadding,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: context.shellTheme.borderRadius(
                    look.hintRadius,
                  ),
                  border: Border.all(
                    color: colors.performanceBad.withValues(
                      alpha: look.hintBorder,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: ShellIcon(
                        Icons.fingerprint_rounded,
                        color: colors.performanceBad,
                        size: look.hintGlyph,
                      ),
                    ),
                    SizedBox(width: look.hintGap),
                    Flexible(
                      child: Text(
                        exhausted
                            ? context.l10n.lockPinAfterFingerprints
                            : context.l10n.lockFingerprintNotRecognized,
                        style: ShellText.base
                            .merge(look.hintText)
                            .copyWith(color: colors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

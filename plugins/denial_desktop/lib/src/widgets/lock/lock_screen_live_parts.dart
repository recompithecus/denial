part of 'lock_screen_layer.dart';

class _DesktopLockEntrance extends StatelessWidget {
  const _DesktopLockEntrance({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = Curves.easeOutCubic.transform(animation.value);
        return Opacity(
          opacity: 0.35 + progress * 0.65,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - progress)),
            child: Transform.scale(
              scale: 0.992 + progress * 0.008,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

enum _LockCredential { pin, password, sim }

/// A part of the lock face the always-on picture leaves out: it fades out as
/// the panel goes to the always-on picture and back in as it lights up.
class _AmbientHidden extends StatelessWidget {
  const _AmbientHidden({required this.opacity, required this.child});

  final Animation<double> opacity;

  /// May be positioned: it sits in a full-size stack of its own.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (opacity == kAlwaysCompleteAnimation) {
      return child;
    }
    return FadeSnapshot(
      opacity: opacity,
      child: Stack(fit: StackFit.expand, children: [child]),
    );
  }
}

class _LiveLockClockBlock extends ConsumerWidget {
  /// The desktop's: every part in one block.
  const _LiveLockClockBlock.desktop({
    required this.style,
    required this.scale,
    required this.scaleAlignment,
    required this.showBattery,
  }) : desktop = true,
       tablet = false,
       caption = null,
       block = null,
       parts = const {
         HomeClockPart.time,
         HomeClockPart.date,
         HomeClockPart.status,
       },
       timeSize = null,
       dateStyle = null,
       dateGap = null;

  /// The mobile face's: one set for every part, so the parts line up.
  _LiveLockClockBlock.face(
    _MobileFace face,
    _FaceText? text, {
    required this.tablet,
    required this.style,
    required this.showBattery,
    required this.parts,
    this.caption,
  }) : desktop = false,
       scale = face.scale,
       scaleAlignment = face.scaleAlignment,
       block = face.clock,
       timeSize = face.timeSize,
       dateStyle = text?.date,
       dateGap = face.timeSize == null ? null : face.centred?.dateGap;

  static final DateTime _unusedTime = DateTime(2000);

  final bool desktop;
  final bool tablet;
  final LockClockStyle style;
  final double scale;
  final Alignment scaleAlignment;
  final bool showBattery;
  final String? caption;
  final Rect? block;
  final Set<HomeClockPart> parts;
  final double? timeSize;
  final TextStyle? dateStyle;
  final double? dateGap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A theme engine's clock may show anything in any of its parts.
    final themed = ShellPieceSlot.drawn(ref, ShellPieces.lockClock);
    final needsClock =
        themed ||
        parts.contains(HomeClockPart.time) ||
        parts.contains(HomeClockPart.date);
    // Keep the status and weather rows' layout size identical across the
    // separate time, date and status layers so none of them shift relative to
    // another.
    final needsStatus =
        showBattery &&
        (themed ||
            parts.contains(HomeClockPart.status) ||
            style != LockClockStyle.classic);
    final needsWeather =
        themed ||
        style != LockClockStyle.classic && style != LockClockStyle.stacked;
    final now = needsClock
        ? (ref.watch(clockProvider).value ?? DateTime.now())
        : _unusedTime;
    final locale = needsClock ? ref.watch(clockLocaleProvider) : '';
    final power = needsStatus
        ? ref.watch(
            effectivePowerStatusProvider.select(HomePowerStatus.fromShell),
          )
        : HomePowerStatus.unknown;
    final weather = needsWeather
        ? HomeWeatherInfo.fromShell(
            ref.watch(weatherProvider).value ??
                ShellWeatherSnapshot.unavailable,
            unit: ref.watch(
              shellSettingsProvider.select(
                (settings) => settings.localization.temperatureUnit,
              ),
            ),
          )
        : HomeWeatherInfo.unavailable;
    return _LockClockBlock(
      clock: HomeClockInfo(
        now: now,
        locale: locale,
        power: power,
        weather: weather,
      ),
      desktop: desktop,
      tablet: tablet,
      style: style,
      scale: scale,
      scaleAlignment: scaleAlignment,
      showBattery: showBattery,
      caption: caption,
      block: block,
      parts: parts,
      timeSize: timeSize,
      dateStyle: dateStyle,
      dateGap: dateGap,
    );
  }
}

class _LiveLockStatusIcons extends ConsumerWidget {
  const _LiveLockStatusIcons({required this.desktop});

  final bool desktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (desktop) {
      final topPadding = MediaQuery.paddingOf(context).top;
      return Positioned(
        top: math.max(24.0, topPadding + 18.0),
        right: 34,
        child: const RepaintBoundary(child: _LiveDesktopLockStatusBar()),
      );
    }
    final battery = ref.watch(batteryProvider);
    return _LockStatusIcons(
      power: ShellPowerStatus(
        state: battery.charging
            ? 'charging'
            : battery.held
            ? 'not charging'
            : 'discharging',
        capacity: battery.capacity,
        fastCharge: false,
        voocCharging: false,
        ppsCharging: false,
        pdCharging: false,
        ppsPower: 0,
        usbPower: 0,
        thermalCpuDeciC: null,
        thermalSvoocDeciC: null,
        thermalPmicDeciC: null,
        thermalExp2DeciC: null,
      ),
      cpu: LoadSeries.empty,
      gpus: const <GpuLoad>[],
      desktop: false,
    );
  }
}

class _LiveDesktopLockStatusBar extends ConsumerWidget {
  const _LiveDesktopLockStatusBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _DesktopLockStatusBar(
      cpu: ref.watch(cpuUsageProvider),
      gpus: ref.watch(gpuUsageProvider),
    );
  }
}

/// What the selected plugins show on the lock screen.
class _LockPluginWidgets extends ConsumerWidget {
  const _LockPluginWidgets({required this.phone});

  final bool phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = <Alignment, List<ShellLockWidget>>{};
    for (final widget in ref.watch(lockWidgetsProvider)) {
      final alignment = widget.alignment(phone: phone);
      if (alignment != null) (places[alignment] ??= []).add(widget);
    }
    return IgnorePointer(
      child: ExcludeFocus(
        child: SafeArea(
          minimum: EdgeInsets.all(phone ? 16 : 32),
          child: Stack(
            children: [
              for (final MapEntry(key: alignment, value: widgets)
                  in places.entries)
                Align(
                  alignment: alignment,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final widget in widgets)
                        KeyedSubtree(
                          key: ValueKey(widget.id),
                          child: Builder(builder: widget.build),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopUnlockPrompt extends StatelessWidget {
  const _DesktopUnlockPrompt({required this.onBegin});

  final VoidCallback onBegin;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final accent = theme.accentPalette;
    final l10n = context.l10n;
    final size = MediaQuery.sizeOf(context);
    return Positioned.fill(
      child: SafeArea(
        minimum: EdgeInsets.fromLTRB(
          24,
          24,
          math.max(32.0, size.width * 0.06),
          24,
        ),
        child: Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            button: true,
            label: l10n.lockSignInSemantics,
            onTap: onBegin,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onBegin,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(420.0, size.width * 0.42),
                  ),
                  child: DecoratedBox(
                    key: const ValueKey<String>('desktop-lock-welcome-panel'),
                    decoration: _desktopLockPanelDecoration(
                      theme: theme,
                      accent: accent,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 26, 28, 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent.subtle,
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox.square(
                              dimension: 52,
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: accent.primary,
                                size: 26,
                              ),
                            ),
                          ),
                          const SizedBox(height: 42),
                          Text(
                            l10n.lockWelcomeBack,
                            style: ShellText.statusClock.copyWith(fontSize: 27),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.lockDesktopPromptDescription,
                            style: ShellText.base.copyWith(
                              color: context.shellColors.textSecondary,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 24),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent.primary,
                              borderRadius: context.shellTheme.borderRadius(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_open_rounded,
                                    size: 18,
                                    color: accent.onPrimary,
                                  ),
                                  const SizedBox(width: 9),
                                  Text(
                                    l10n.lockUnlock,
                                    style: ShellText.cardTitle.copyWith(
                                      color: accent.onPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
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

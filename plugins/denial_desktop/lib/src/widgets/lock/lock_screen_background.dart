part of 'lock_screen_layer.dart';

class _LockBackdrop extends ConsumerWidget {
  const _LockBackdrop({
    this.output,
    this.clientShown = kAlwaysCompleteAnimation,
    this.stillOnly = false,
  });

  final DisplayOutput? output;

  /// 1 while a wallpaper client shows, 0 where the always-on picture keeps
  /// the still under it. At 0 nothing asks the client for frames.
  final Animation<double> clientShown;

  /// Only the shell's picture, whatever client covers it: the depth cut's.
  final bool stillOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(
      shellSettingsProvider.select((value) => value.lockScreen),
    );
    final output = this.output;
    final picture = lockWallpaper(
      settings,
      ref.watch(
        wallpaperControllerProvider.select((state) => state.assignment),
      ),
      output?.name,
    );
    // A phone's wallpaper client, such as a video, shows unblurred over the
    // captured picture, under the same dim.
    final client =
        !stillOnly &&
        output == null &&
        ref.watch(lockWallpaperClientProvider) != null;
    final desktopWallpaper = output == null
        ? const ShellWallpaper()
        : ShellOutputWallpaper(output: output);
    final backdrop = RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _LockFillPainter(color: context.shellColors.background),
          ),
          ClipRect(
            child: ImageFiltered(
              key: ValueKey<String>(
                output == null
                    ? 'lock-wallpaper-blur'
                    : 'lock-wallpaper-blur-${output.monitorId}',
              ),
              enabled: settings.blurRadius > 0,
              imageFilter: ImageFilter.blur(
                sigmaX: settings.blurRadius,
                sigmaY: settings.blurRadius,
                tileMode: TileMode.clamp,
              ),
              child: !picture.own
                  ? desktopWallpaper
                  : LayoutBuilder(
                      builder: (context, constraints) => PlacedWallpaperImage(
                        resource: picture.resource,
                        targetPixelSize:
                            output?.pixelSize ??
                            constraints.biggest *
                                MediaQuery.devicePixelRatioOf(context),
                        alignment: picture.alignment,
                        zoom: picture.zoom,
                        errorBuilder: (_) => desktopWallpaper,
                      ),
                    ),
            ),
          ),
          CustomPaint(
            painter: _LockFillPainter(
              color: ShellMediaColors.darkness.withValues(
                alpha: settings.dimAmount,
              ),
            ),
          ),
        ],
      ),
    );
    if (!client) {
      return backdrop;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        backdrop,
        FadeTransition(
          opacity: clientShown,
          child: const MobileWallpaperClient(onLock: true),
        ),
        // The client's dim goes with it: the still has its own.
        CustomPaint(
          painter: _LockFillPainter(
            color: ShellMediaColors.darkness.withValues(
              alpha: settings.dimAmount,
            ),
            opacity: clientShown,
          ),
        ),
      ],
    );
  }
}

/// Uses round-rect geometry with an imperceptible radius so the backdrop obeys
/// lock-stage transforms without entering Impeller's UberSDF rect path.
class _LockFillPainter extends CustomPainter {
  const _LockFillPainter({
    required this.color,
    this.opacity = kAlwaysCompleteAnimation,
  }) : super(repaint: opacity);

  final Color color;
  final Animation<double> opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = opacity.value;
    if (shown <= 0.0) {
      return;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(0.01)),
      Paint()..color = color.withValues(alpha: color.a * shown),
    );
  }

  @override
  bool shouldRepaint(covariant _LockFillPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.opacity != opacity;
  }
}

class _LockStatusIcons extends StatelessWidget {
  const _LockStatusIcons({
    required this.power,
    required this.cpu,
    required this.gpus,
    required this.desktop,
  });

  final ShellPowerStatus power;
  final LoadSeries cpu;
  final List<GpuLoad> gpus;
  final bool desktop;

  /// The phone's status row: its top, and its height, the operator's line.
  static double phoneTop(BuildContext context) =>
      math.max(22.0, MediaQuery.paddingOf(context).top + 18.0);
  static const double phoneRowHeight = 15.0;

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    if (desktop) {
      return Positioned(
        top: math.max(24.0, topPadding + 18.0),
        right: 34,
        child: _DesktopLockStatusBar(cpu: cpu, gpus: gpus),
      );
    }
    // The operator sits opposite the icons, as far in from the left edge as
    // the battery is from the right. A theme may keep them white, as the
    // clock is; null takes the theme's ink.
    final ink = context.shellTokens.lock.statusInFaceInk
        ? ShellMediaColors.lightForeground
        : null;
    return Positioned(
      top: phoneTop(context),
      left: 28,
      right: 28,
      child: Opacity(
        opacity: 0.92,
        child: Row(
          children: [
            Expanded(child: _LockOperatorName(color: ink)),
            const SizedBox(width: 16),
            PluginStatusMarks(lockScreen: true, color: ink),
            StatusIconCluster(battery: power.batteryStatus, color: ink),
          ],
        ),
      ),
    );
  }
}

class _LockOperatorName extends ConsumerWidget {
  const _LockOperatorName({this.color});

  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(
      mobileNetworkProvider.select(
        (discovery) => discovery.isLoading || discovery.hasError
            ? ''
            : discovery.value?.operatorName ?? '',
      ),
    );
    return Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: ShellText.base.copyWith(
        color: color ?? context.shellColors.textPrimary,
        fontSize: _LockStatusIcons.phoneRowHeight,
        height: 1,
        fontWeight: context.textWeight(FontWeight.w600),
        letterSpacing: 0,
      ),
    );
  }
}

class _DesktopLockStatusBar extends StatelessWidget {
  const _DesktopLockStatusBar({required this.cpu, required this.gpus});

  final LoadSeries cpu;
  final List<GpuLoad> gpus;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      container: true,
      label: l10n.lockPerformanceStatusLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.shellTheme.panelColor(
            context.shellColors.panelBackground,
          ),
          borderRadius: context.shellTheme.borderRadius(16),
          border: Border.all(color: context.shellColors.hairlineSoft),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DesktopPerformanceMetric(
                icon: Icons.memory_rounded,
                label: l10n.lockCpuLabel,
                series: cpu,
              ),
              for (final gpu in gpus) ...[
                const SizedBox(width: 8),
                _DesktopPerformanceMetric(
                  icon: Icons.developer_board_rounded,
                  label: gpu.label,
                  series: gpu.series,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopPerformanceMetric extends StatelessWidget {
  const _DesktopPerformanceMetric({
    required this.icon,
    required this.label,
    required this.series,
  });

  final IconData icon;
  final String label;
  final LoadSeries series;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final usage = series.current;
    final value = usage == null
        ? l10n.lockMetricUnavailable
        : l10n.settingsPercent((usage * 100).round());
    final temperature = series.temperatureC;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.shellTheme.veiled(
          context.shellColors.surfaceContainerHigh,
          0.72,
        ),
        borderRadius: context.shellTheme.borderRadius(11),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ShellIcon(icon, size: 15, color: context.shellColors.textTertiary),
            const SizedBox(width: 7),
            Text(
              l10n.lockPerformanceMetric(label, value),
              style: context.textRoles.cardTitle.copyWith(fontSize: 11),
            ),
            if (temperature != null) ...[
              const SizedBox(width: 7),
              Text(
                l10n.lockTemperature(temperature.round()),
                style: ShellText.base.copyWith(
                  color: context.shellColors.textTertiary,
                  fontSize: 10,
                  fontWeight: context.textWeight(FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LockClockBlock extends StatelessWidget {
  const _LockClockBlock({
    required this.clock,
    required this.desktop,
    this.tablet = false,
    this.style = LockClockStyle.classic,
    required this.scale,
    this.scaleAlignment = Alignment.center,
    required this.showBattery,
    this.caption,
    this.block,
    this.parts = const {
      HomeClockPart.time,
      HomeClockPart.date,
      HomeClockPart.status,
    },
    this.timeSize,
    this.dateStyle,
    this.dateGap,
  });

  final HomeClockInfo clock;
  final bool desktop;
  final bool tablet;
  final LockClockStyle style;
  final double scale;
  final Alignment scaleAlignment;
  final bool showBattery;

  /// A line over the date.
  final String? caption;

  /// Mobile: the time block, from [_MobileFace.clock].
  final Rect? block;

  /// Mobile draws the time under the wallpaper's subject and the date and
  /// battery row over it, as two blocks with the same layout.
  final Set<HomeClockPart> parts;

  /// Mobile, classic, from the theme's centred face: the time's size, the
  /// date's style and its gap to the digits; null keeps Denial's.
  final double? timeSize;
  final TextStyle? dateStyle;
  final double? dateGap;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final block =
        this.block ??
        Rect.fromLTRB(
          math.max(48.0, size.width * 0.065),
          math.max(
            72.0,
            size.height * (style == LockClockStyle.classic ? 0.22 : 0.20),
          ),
          size.width * 0.52,
          math.max(
                72.0,
                size.height * (style == LockClockStyle.classic ? 0.22 : 0.20),
              ) +
              (style == LockClockStyle.classic
                  ? math.min(280.0, size.height * 0.36)
                  : math.min(340.0, size.height * 0.44)),
        );

    final effectiveAlignment = desktop
        ? switch (style) {
            LockClockStyle.editorial => Alignment.topLeft,
            LockClockStyle.compact ||
            LockClockStyle.mono => Alignment.centerLeft,
            LockClockStyle.classic ||
            LockClockStyle.stacked => Alignment.center,
          }
        : scaleAlignment;

    // Mobile stretches the classic time upward with the date on top, painted
    // above the block, which reserves room for them.
    final reserve = desktop || style != LockClockStyle.classic
        ? 0.0
        : block.height;
    final horizontalPadding = desktop
        ? EdgeInsets.zero
        : EdgeInsets.symmetric(
            horizontal: !tablet && style == LockClockStyle.editorial
                ? math.max(28.0, math.min(block.width, 640.0) * 0.065)
                : 24.0,
          );
    return Positioned(
      left: block.left,
      width: block.width,
      top: block.top - reserve,
      height: block.height + reserve,
      child: Padding(
        padding: EdgeInsets.only(top: reserve) + horizontalPadding,
        child: Transform.scale(
          alignment: effectiveAlignment,
          scale: scale,
          child: RepaintBoundary(
            child: ShellPieceSlot(
              piece: ShellPieces.lockClock,
              facts: LockClockFacts(
                clock: clock,
                parts: parts,
                showStatus: showBattery,
                place: desktop
                    ? LockClockPlace.desktop
                    : tablet
                    ? LockClockPlace.tablet
                    : LockClockPlace.phone,
                style: style,
                caption: caption,
              ),
              original: HomeClockWidget(
                clock: clock,
                style: style,
                showStatus: showBattery,
                timeStretch: desktop ? 1.0 : 2.0,
                detailsAbove: !desktop,
                leftAligned: desktop,
                centeredBlock: tablet,
                dateColor: desktop
                    ? ShellMediaColors.lightForegroundSecondary
                    : ShellMediaColors.lightForeground,
                caption: caption,
                parts: parts,
                timeSize: timeSize,
                dateStyle: dateStyle,
                dateGap: dateGap,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The lock glyph centred near the top of the mobile face: under the status
/// row, or in it ([ShellLockTokens.glyphPlacement]).
class _LockGlyph extends StatelessWidget {
  const _LockGlyph({required this.area});

  /// The part of the screen it centres in.
  final Rect area;

  /// Where the glyph's box starts from the top.
  static double top(BuildContext context, ShellLockTokens look) =>
      switch (look.glyphPlacement) {
        ShellLockGlyphPlacement.belowStatus =>
          MediaQuery.sizeOf(context).height / 16 - look.glyph / 2,
        ShellLockGlyphPlacement.statusRow =>
          _LockStatusIcons.phoneTop(context) +
              (_LockStatusIcons.phoneRowHeight - look.glyph) / 2,
      };

  /// The foot of the status row with the glyph in it.
  static double statusRowBottom(BuildContext context, ShellLockTokens look) =>
      math.max(
        _LockStatusIcons.phoneTop(context) + _LockStatusIcons.phoneRowHeight,
        top(context, look) + look.glyph,
      );

  @override
  Widget build(BuildContext context) {
    final look = context.shellTokens.lock;
    return Positioned(
      left: area.left,
      width: area.width,
      top: top(context, look),
      child: Center(
        child: ShellBuiltInIcon(
          Icons.lock_rounded,
          size: look.glyph,
          color: ShellMediaColors.lightForeground,
        ),
      ),
    );
  }
}

/// Black behind the face's date and time ([ShellLockTokens.faceScrim]):
/// upright down to the time's foot, fading out by the notifications;
/// turned and split over the clock's half, fading out at its edge.
class _LockFaceScrim extends StatelessWidget {
  const _LockFaceScrim({required this.face, required this.alpha});

  final _MobileFace face;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final centred = face.centred;
    final dark = ShellMediaColors.darkness.withValues(alpha: alpha);
    final clear = ShellMediaColors.darkness.withValues(alpha: 0);
    if (face.split && centred != null) {
      final width = size.width / 2;
      return Positioned(
        left: 0,
        top: 0,
        width: width,
        height: size.height,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [dark, dark, clear],
                stops: [0, (width - centred.margin) / width, 1],
              ),
            ),
          ),
        ),
      );
    }
    final hold = face.timeBottom;
    final end = hold + (centred?.notesGap ?? 0.0);
    if (end <= 0) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      top: 0,
      width: size.width,
      height: end,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [dark, dark, clear],
              stops: [0, (hold / end).clamp(0.0, 1.0), 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// The swipe-up pill of the mobile face: as wide as the navigation pill and
/// centred where it sits. It stays put and fades out as the face is swiped
/// away.
class _LockSwipePill extends StatelessWidget {
  const _LockSwipePill({
    required this.face,
    required this.fadeDistance,
    required this.area,
  });

  final ValueListenable<Offset> face;
  final double fadeDistance;

  /// The part of the screen it centres in.
  final Rect area;

  @override
  Widget build(BuildContext context) {
    // BottomGestureHandle centres the navigation pill below the top 20 px of
    // its hit area.
    return Positioned(
      left: area.left,
      width: area.width,
      bottom: ReferenceShellMetrics.gestureBottomInset,
      height: ReferenceShellMetrics.gestureHitHeight,
      child: Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Center(
          child: IgnorePointer(
            child: CustomPaint(
              size: const Size(180, 5),
              painter: _LockSwipePillPainter(
                face: face,
                fadeDistance: fadeDistance,
                color: context.shellColors.gesturePill,
                radius: context.shellTheme.borderRadius(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LockSwipePillPainter extends CustomPainter {
  _LockSwipePillPainter({
    required this.face,
    required this.fadeDistance,
    required this.color,
    required this.radius,
  }) : super(repaint: face);

  final ValueListenable<Offset> face;
  final double fadeDistance;
  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = 1.0 - _swiped(face, fadeDistance);
    if (alpha <= 0.0) {
      return;
    }
    canvas.drawRRect(
      radius.toRRect(Offset.zero & size),
      Paint()
        ..isAntiAlias = true
        ..color = color.withValues(alpha: color.a * alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _LockSwipePillPainter oldDelegate) =>
      oldDelegate.face != face ||
      oldDelegate.fadeDistance != fadeDistance ||
      oldDelegate.color != color ||
      oldDelegate.radius != radius;
}

/// How far the face has been swiped toward gone for marks that stay put:
/// 0 at rest, 1 once it has moved [fadeDistance] up.
double _swiped(ValueListenable<Offset> face, double fadeDistance) =>
    fadeDistance > 0.0 ? (-face.value.dy / fadeDistance).clamp(0.0, 1.0) : 0.0;

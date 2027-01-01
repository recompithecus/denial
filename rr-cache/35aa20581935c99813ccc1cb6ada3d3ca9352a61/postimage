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
    final displayLayout = output == null
        ? ref.watch(displayLayoutProvider)
        : null;
    final wallpaperState = ref.watch(
      wallpaperControllerProvider.select(
        (state) =>
            (assignment: state.assignment, outgoing: state.outgoingAssignment),
      ),
    );
    final picture = lockWallpaper(
      settings,
      wallpaperState.assignment,
      output?.name,
    );
    final expectedImages = output != null || picture.own
        ? 1
        : math.max(1, displayLayout?.outputs.length ?? 1);
    final layoutSignature = output != null
        ? output.pixelSize
        : displayLayout?.outputs
              .map((o) => (o.name, o.logicalRect, o.pixelSize))
              .toList(growable: false);
    // A phone's wallpaper client, such as a video, shows unblurred over the
    // captured picture, under the same dim.
    final client =
        !stillOnly &&
        output == null &&
        ref.watch(lockWallpaperClientProvider) != null;
    final desktopWallpaper = output == null
        ? const ShellWallpaper()
        : ShellOutputWallpaper(output: output);
    final rawWallpaper = !picture.own
        ? desktopWallpaper
        : LayoutBuilder(
            builder: (context, constraints) => PlacedWallpaperImage(
              resource: picture.resource,
              targetPixelSize:
                  output?.pixelSize ??
                  constraints.biggest * MediaQuery.devicePixelRatioOf(context),
              alignment: picture.alignment,
              zoom: picture.zoom,
              errorBuilder: (_) => desktopWallpaper,
            ),
          );
    final blurredWallpaper = ClipRect(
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
        child: rawWallpaper,
      ),
    );
    final backdrop = RepaintBoundary(
      child: settings.blurRadius > 0 && wallpaperState.outgoing == null
          ? _CachedBlurredBackdrop(
              cacheKey: (
                output?.monitorId,
                picture.own,
                picture.resource,
                picture.alignment,
                picture.zoom,
                wallpaperState.assignment,
                settings.blurRadius,
                settings.dimAmount,
                context.shellColors.background,
                layoutSignature == null
                    ? null
                    : (layoutSignature is List
                          ? Object.hashAll(layoutSignature)
                          : layoutSignature),
              ),
              expectedImages: expectedImages,
              backgroundColor: context.shellColors.background,
              dimAmount: settings.dimAmount,
              liveBuilder: (onPainted) => ClipRect(
                child: ImageFiltered(
                  key: ValueKey<String>(
                    output == null
                        ? 'lock-wallpaper-blur'
                        : 'lock-wallpaper-blur-${output.monitorId}',
                  ),
                  imageFilter: ImageFilter.blur(
                    sigmaX: settings.blurRadius,
                    sigmaY: settings.blurRadius,
                    tileMode: TileMode.clamp,
                  ),
                  child: !picture.own && output == null
                      ? ShellWallpaper(onPainted: (_) => onPainted())
                      : rawWallpaper,
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _LockFillPainter(
                    color: context.shellColors.background,
                  ),
                ),
                blurredWallpaper,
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

class _LockStatusIcons extends ConsumerWidget {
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

  static const double _rowHeight = 30;

  /// Where a phone's status row is, save for a camera in a corner.
  static StatusRowPlace place(BuildContext context, WidgetRef ref) =>
      StatusRowPlace.watch(
        context,
        ref,
        centerY:
            math.max(22.0, MediaQuery.paddingOf(context).top + 18.0) +
            _LockOperatorName.size / 2,
        inset: 28,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topPadding = MediaQuery.paddingOf(context).top;
    if (desktop) {
      return Positioned(
        top: math.max(24.0, topPadding + 18.0),
        right: 34,
        child: _DesktopLockStatusBar(cpu: cpu, gpus: gpus),
      );
    }
    // The operator sits opposite the icons, as far in from the left edge as
    // the battery is from the right, save for a camera in a corner. Apply the
    // 0.92 alpha directly to the foreground color instead of wrapping the row
    // in an Opacity layer so direct-draw never hits a saveLayer-overlap
    // fallback on the lock screen. A theme may keep them white, as the clock
    // is.
    final baseColor = context.shellTokens.lock.statusInFaceInk
        ? ShellMediaColors.lightForeground
        : context.shellColors.textPrimary;
    final foreground = baseColor.withValues(alpha: baseColor.a * 0.92);
    final row = place(context, ref);
    return Positioned(
      top: row.centerY - _rowHeight / 2,
      height: _rowHeight,
      left: row.left,
      right: row.right,
      child: Row(
        children: [
          Expanded(child: _LockOperatorName(color: foreground)),
          const SizedBox(width: 16),
          PluginStatusMarks(lockScreen: true, color: foreground),
          StatusIconCluster(battery: power.batteryStatus, color: foreground),
        ],
      ),
    );
  }
}

class _LockOperatorName extends ConsumerWidget {
  const _LockOperatorName({this.color});

  static const double size = 15 * ReferenceShellMetrics.statusRowScale;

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
        fontSize: size,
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
  const _LockGlyph({required this.area, required this.statusRow});

  /// The part of the screen it centres in.
  final Rect area;
  final StatusRowPlace statusRow;

  /// Where the glyph's box starts from the top.
  static double top(
    BuildContext context,
    ShellLockTokens look,
    StatusRowPlace statusRow,
  ) => switch (look.glyphPlacement) {
    ShellLockGlyphPlacement.belowStatus =>
      MediaQuery.sizeOf(context).height / 16 - look.glyph / 2,
    ShellLockGlyphPlacement.statusRow => statusRow.centerY - look.glyph / 2,
  };

  /// The foot of the status row with the glyph in it.
  static double statusRowBottom(
    BuildContext context,
    ShellLockTokens look,
    StatusRowPlace statusRow,
  ) => math.max(
    statusRow.centerY + _LockOperatorName.size / 2,
    top(context, look, statusRow) + look.glyph,
  );

  @override
  Widget build(BuildContext context) {
    final look = context.shellTokens.lock;
    return Positioned(
      left: area.left,
      width: area.width,
      top: top(context, look, statusRow),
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

/// Caches the blurred and dimmed static lock wallpaper as a single opaque
/// [ui.Image] so sliding the lock screen during unlock draws one opaque
/// direct-draw texture quad (occlusion-culling the hidden desktop and acting as
/// a zero-split direct frost source for lock glass) instead of re-running a
/// full-screen [ImageFiltered] blur into a new Vulkan slice on every frame.
class _CachedBlurredBackdrop extends StatefulWidget {
  const _CachedBlurredBackdrop({
    required this.cacheKey,
    required this.expectedImages,
    required this.backgroundColor,
    required this.dimAmount,
    required this.liveBuilder,
  });

  final Object cacheKey;
  final int expectedImages;
  final Color backgroundColor;
  final double dimAmount;
  final Widget Function(VoidCallback onSourcePainted) liveBuilder;

  @override
  State<_CachedBlurredBackdrop> createState() => _CachedBlurredBackdropState();
}

class _CachedBlurredBackdropState extends State<_CachedBlurredBackdrop> {
  static const int _maxCached = 2;
  static const int _maxRetries = 10;
  static const Duration _settleDelay = Duration(milliseconds: 120);
  static const Duration _retryDelay = Duration(milliseconds: 60);
  static final Map<Object, ui.Image> _cache = <Object, ui.Image>{};
  static final Set<Object> _baking = <Object>{};
  static final Set<VoidCallback> _listeners = <VoidCallback>{};

  final GlobalKey _boundaryKey = GlobalKey();
  Timer? _timer;
  Object? _activeFullKey;
  double _activeDpr = 1.0;
  bool _postFrameScheduled = false;
  bool _settling = false;
  int _retries = 0;

  static void _notify() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
  }

  static void _disposeLater(ui.Image image) {
    SchedulerBinding.instance.addPostFrameCallback((_) => image.dispose());
  }

  static int _countLoadedImages(RenderObject root) {
    var count = 0;
    void visit(RenderObject node) {
      if (node is RenderImage && node.image != null) {
        count += 1;
      }
      node.visitChildren(visit);
    }

    visit(root);
    return count;
  }

  void _onCacheChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _listeners.add(_onCacheChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _listeners.remove(_onCacheChanged);
    super.dispose();
  }

  void _scheduleBake(Object fullKey, double dpr, {required bool immediate}) {
    if (_activeFullKey != fullKey) {
      _retries = 0;
    }
    _activeFullKey = fullKey;
    _activeDpr = dpr;
    if (_cache.containsKey(fullKey) || _baking.contains(fullKey)) return;
    _timer?.cancel();
    if (immediate) {
      _settling = false;
      if (_postFrameScheduled) return;
      _postFrameScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _postFrameScheduled = false;
        if (!mounted || _activeFullKey != fullKey) return;
        unawaited(_bake(fullKey, dpr));
      });
      return;
    }
    _settling = true;
    _timer = Timer(_settleDelay, () {
      _settling = false;
      unawaited(_bake(fullKey, dpr));
    });
  }

  void _scheduleRetry(Object fullKey, double dpr) {
    if (_retries >= _maxRetries ||
        _cache.containsKey(fullKey) ||
        _baking.contains(fullKey)) {
      return;
    }
    _retries += 1;
    _timer?.cancel();
    _timer = Timer(_retryDelay, () => unawaited(_bake(fullKey, dpr)));
  }

  void _onSourcePainted() {
    final fullKey = _activeFullKey;
    if (fullKey == null || _settling || _cache.containsKey(fullKey)) return;
    _retries = 0;
    _scheduleBake(fullKey, _activeDpr, immediate: true);
  }

  Future<void> _bake(Object fullKey, double dpr) async {
    _timer = null;
    if (!mounted ||
        _activeFullKey != fullKey ||
        _cache.containsKey(fullKey) ||
        _baking.contains(fullKey)) {
      return;
    }
    final renderObject = _boundaryKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary ||
        !renderObject.attached ||
        !renderObject.hasSize ||
        renderObject.size.isEmpty ||
        renderObject.debugNeedsPaint ||
        _countLoadedImages(renderObject) < widget.expectedImages) {
      _scheduleRetry(fullKey, dpr);
      return;
    }
    _baking.add(fullKey);
    try {
      final rawBlurred = await renderObject.toImage(pixelRatio: dpr);
      final ui.Image image;
      try {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(
          widget.backgroundColor.withValues(alpha: 1.0),
          BlendMode.src,
        );
        canvas.drawImage(rawBlurred, Offset.zero, Paint());
        if (widget.dimAmount > 0.0) {
          canvas.drawColor(
            ShellMediaColors.darkness.withValues(alpha: widget.dimAmount),
            BlendMode.srcOver,
          );
        }
        final picture = recorder.endRecording();
        try {
          image = await picture.toImage(rawBlurred.width, rawBlurred.height);
        } finally {
          picture.dispose();
        }
      } finally {
        rawBlurred.dispose();
      }
      if (_cache.containsKey(fullKey)) {
        image.dispose();
        return;
      }
      if (_cache.length >= _maxCached) {
        final oldestKey = _cache.keys.first;
        final oldest = _cache.remove(oldestKey);
        if (oldest != null) _disposeLater(oldest);
      }
      _cache[fullKey] = image;
      _notify();
    } catch (_) {
      // Leave live ImageFiltered active if offscreen capture fails.
    } finally {
      _baking.remove(fullKey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        final fullKey = (
          widget.cacheKey,
          size.width.round(),
          size.height.round(),
          (dpr * 100).round(),
        );
        final cached = _cache[fullKey];
        if (cached != null) {
          _activeFullKey = fullKey;
          _activeDpr = dpr;
          _settling = false;
          _timer?.cancel();
          return RawImage(
            image: cached,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.low,
          );
        }
        final isFirstKey = _activeFullKey == null;
        if (_activeFullKey != fullKey ||
            (_timer == null && !_postFrameScheduled && _retries == 0)) {
          _scheduleBake(fullKey, dpr, immediate: isFirstKey);
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _LockFillPainter(color: widget.backgroundColor),
            ),
            RepaintBoundary(
              key: _boundaryKey,
              child: widget.liveBuilder(_onSourcePainted),
            ),
            CustomPaint(
              painter: _LockFillPainter(
                color: ShellMediaColors.darkness.withValues(
                  alpha: widget.dimAmount,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

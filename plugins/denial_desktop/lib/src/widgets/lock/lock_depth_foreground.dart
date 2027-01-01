part of 'lock_screen_layer.dart';

/// Shared decoded subject mask and blurred halo masks for [_LockDepthForeground].
///
/// The standalone phone unmounts [LockScreenLayer] while unlocked, so keeping
/// the decoded mask and its baked halo blur warm across locks lets a power
/// press from home fade in the always-on picture with its depth focus already
/// painted on frame 1.
class _LockDepthMaskCache {
  static const int _maxBaked = 4;
  static const Duration _waitLimit = Duration(milliseconds: 600);

  static String? _wallpaper;
  static int? _masks;
  static int _generation = 0;
  static ui.Image? _source;
  static bool _sourceLoaded = false;
  static Future<void>? _loadFuture;
  static final Map<int, ui.Image> _baked = <int, ui.Image>{};
  static final Map<int, Future<void>> _bakeFutures = <int, Future<void>>{};
  static final Set<VoidCallback> _listeners = <VoidCallback>{};

  static void addListener(VoidCallback listener) => _listeners.add(listener);

  static void removeListener(VoidCallback listener) =>
      _listeners.remove(listener);

  static void _notify() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
  }

  static void _disposeLater(Iterable<ui.Image> images) {
    final stale = images.toList(growable: false);
    if (stale.isEmpty) {
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      for (final image in stale) {
        image.dispose();
      }
    });
  }

  static int get generation => _generation;

  static int _sigmaKey(double sigma) => (sigma * 1000).round();

  static int sigmaKey(double sigma) => _sigmaKey(sigma);

  static void _syncSource(
    String? wallpaper,
    int masks,
    RuntimePaths runtimePaths,
  ) {
    if (wallpaper == _wallpaper &&
        masks == _masks &&
        (_sourceLoaded || _loadFuture != null)) {
      return;
    }
    if (wallpaper != _wallpaper || masks != _masks) {
      _generation++;
      _CachedDepthCutoutState.invalidateAll();
      final stale = <ui.Image>[?_source, ..._baked.values];
      _source = null;
      _sourceLoaded = false;
      _loadFuture = null;
      _baked.clear();
      _bakeFutures.clear();
      _wallpaper = wallpaper;
      _masks = masks;
      _disposeLater(stale);
    }
    if (wallpaper == null) {
      _sourceLoaded = true;
      return;
    }
    final generation = _generation;
    _loadFuture = _load(wallpaper, runtimePaths, generation);
  }

  static Future<void> _load(
    String wallpaper,
    RuntimePaths runtimePaths,
    int generation,
  ) async {
    ui.Image? image;
    try {
      final directory = wallpaperDepthDirectory(runtimePaths);
      final sidecar = jsonDecode(
        await File('$directory/lock-mask.json').readAsString(),
      );
      if (sidecar is Map && sidecar['wallpaper'] == wallpaper) {
        final codec = await ui.instantiateImageCodec(
          await File('$directory/lock-mask.png').readAsBytes(),
        );
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      }
    } on Object {
      image = null;
    }
    if (generation != _generation) {
      image?.dispose();
      return;
    }
    _source = image;
    _sourceLoaded = true;
    _loadFuture = null;
    _notify();
  }

  static ui.Image? sourceFor(
    String? wallpaper,
    int masks,
    RuntimePaths runtimePaths,
  ) {
    _syncSource(wallpaper, masks, runtimePaths);
    return _source;
  }

  static ui.Image? maskFor(ui.Image source, double sigma) {
    if (sigma <= 0.0) {
      return source;
    }
    final key = _sigmaKey(sigma);
    final cached = _baked[key];
    if (cached != null) {
      return cached;
    }
    if (!_bakeFutures.containsKey(key)) {
      final generation = _generation;
      _bakeFutures[key] = _bake(source, sigma, key, generation);
    }
    return null;
  }

  /// Blurs the mask once with the backdrop's blur, in mask pixels.
  static Future<void> _bake(
    ui.Image source,
    double sigma,
    int key,
    int generation,
  ) async {
    ui.Image? result;
    try {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImage(
        source,
        Offset.zero,
        Paint()
          ..imageFilter = ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.clamp,
          ),
      );
      final picture = recorder.endRecording();
      result = await picture.toImage(source.width, source.height);
      picture.dispose();
    } on Object {
      result = null;
    }
    if (generation != _generation) {
      result?.dispose();
      return;
    }
    _bakeFutures.remove(key);
    if (result == null) {
      return;
    }
    if (_baked.length >= _maxBaked && !_baked.containsKey(key)) {
      final oldestKey = _baked.keys.first;
      final oldest = _baked.remove(oldestKey);
      if (oldest != null) {
        _disposeLater([oldest]);
      }
    }
    final previous = _baked[key];
    _baked[key] = result;
    if (previous != null) {
      _disposeLater([previous]);
    }
    _notify();
  }

  /// Waits briefly for any in-flight mask load or blur bake so the always-on
  /// picture does not latch before the depth foreground has painted.
  static Future<void> waitPending() async {
    final deadline = DateTime.now().add(_waitLimit);
    while (_loadFuture != null || _bakeFutures.isNotEmpty) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        return;
      }
      final pending = <Future<void>>[?_loadFuture, ..._bakeFutures.values];
      try {
        await Future.wait(pending).timeout(remaining);
      } on Object {
        return;
      }
      await SchedulerBinding.instance.endOfFrame;
    }
  }
}

/// Depth effect: the subject cut out of the lock wallpaper, drawn over the
/// clock so the clock sits behind it. The mask comes from the optional
/// `wallpaper-depth` program ([wallpaperDepthProvider]):
/// `lock-mask.png` (alpha marks the subject, in wallpaper space) with a
/// sidecar naming the wallpaper it belongs to. This layer is the backdrop
/// again, kept where the mask is, with the mask blurred like the backdrop:
/// away from the clock it matches the backdrop under it exactly.
///
/// Over a wallpaper client there is no cut on the lit lock screen: its
/// picture is not the shell's. With `lockScreen.alwaysOnContent` at
/// `wallpaper` the always-on picture is the still under the client, and the
/// cut comes with it, by [ambient].
class _LockDepthForeground extends ConsumerStatefulWidget {
  const _LockDepthForeground({
    this.spread = 0.0,
    this.warmOnly = false,
    this.ambient = kAlwaysDismissedAnimation,
  });

  /// Blur beyond the backdrop's, in logical pixels: a spread mask lights
  /// the scene around the subject instead of cutting the subject out.
  final double spread;

  /// Only load and bake the mask into [_LockDepthMaskCache], without mounting
  /// a painted backdrop layer.
  final bool warmOnly;

  /// 1 while the always-on picture shows the still a client covers. Unused
  /// without a client.
  final Animation<double> ambient;

  @override
  ConsumerState<_LockDepthForeground> createState() =>
      _LockDepthForegroundState();
}

class _LockDepthForegroundState extends ConsumerState<_LockDepthForeground> {
  ui.Image? _shaderMask;
  (double, double, double)? _shaderKey;
  ShaderCallback? _shaderCallback;

  @override
  void initState() {
    super.initState();
    _LockDepthMaskCache.addListener(_onMaskCacheChanged);
  }

  @override
  void dispose() {
    _LockDepthMaskCache.removeListener(_onMaskCacheChanged);
    _clearShader();
    super.dispose();
  }

  void _onMaskCacheChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _clearShader() {
    _shaderMask = null;
    _shaderKey = null;
    _shaderCallback = null;
  }

  ShaderCallback _shaderCallbackFor(
    ui.Image mask,
    double cover,
    double tx,
    double ty,
  ) {
    final key = (cover, tx, ty);
    final cached = _shaderCallback;
    if (cached != null && identical(_shaderMask, mask) && _shaderKey == key) {
      return cached;
    }
    final matrix = Matrix4.diagonal3Values(cover, cover, 1.0)
      ..setTranslationRaw(tx, ty, 0.0);
    final shader = ImageShader(
      mask,
      TileMode.clamp,
      TileMode.clamp,
      matrix.storage,
      filterQuality: FilterQuality.medium,
    );
    _shaderMask = mask;
    _shaderKey = key;
    return _shaderCallback = (_) => shader;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(
      shellSettingsProvider.select((value) => value.lockScreen),
    );
    final client = ref.watch(lockWallpaperClientProvider) != null;
    if (client && settings.alwaysOnContent != AlwaysOnContent.wallpaper) {
      return const SizedBox.shrink();
    }
    final outputName = ref.watch(
      sceneDisplayLayoutProvider(ShellPart.of(context))
          .select((layout) => layout?.mainOutput?.name),
    );
    final wallpaperState = ref.watch(
      wallpaperControllerProvider.select(
        (state) =>
            (assignment: state.assignment, outgoing: state.outgoingAssignment),
      ),
    );
    final assignment = wallpaperState.assignment;
    final picture = lockWallpaper(settings, assignment, outputName);
    final wallpaper = picture.resource.kind == WallpaperResourceKind.file
        ? picture.resource.path
        : null;
    // A new mask may be for this wallpaper: read the cache again.
    final masks = ref.watch(wallpaperDepthProvider);
    final source = _LockDepthMaskCache.sourceFor(
      wallpaper,
      masks,
      ref.read(runtimePathsProvider),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (source == null || size.isEmpty) {
          return const SizedBox.shrink();
        }
        // The part of the mask the screen shows, by the picture's own rule.
        final shown = wallpaperSourceRect(
          imageSize: Size(source.width.toDouble(), source.height.toDouble()),
          screenSize: size,
          alignment: picture.alignment,
          zoom: picture.zoom,
        );
        final cover = size.width / shown.width;
        final sigma = (settings.blurRadius + widget.spread) / cover;
        final mask = _LockDepthMaskCache.maskFor(source, sigma);
        if (widget.warmOnly) {
          final normalSigma = settings.blurRadius / cover;
          final normalMask = _LockDepthMaskCache.maskFor(source, normalSigma);
          final displayLayout = ref.read(displayLayoutProvider);
          final singleDisplay = (displayLayout?.outputs.length ?? 1) <= 1;
          if (normalMask != null &&
              wallpaperState.outgoing == null &&
              singleDisplay &&
              !client) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final bgColor = context.shellColors.background;
            final darkness = picture.own
                ? 0.0
                : (outputName == null
                      ? assignment.allDarkness
                      : assignment.darknessForOutput(outputName));
            final cacheKey = (
              wallpaper,
              picture.own,
              picture.resource,
              picture.alignment,
              picture.zoom,
              assignment,
              settings.blurRadius,
              settings.dimAmount,
              0.0,
              _LockDepthMaskCache.generation,
              _LockDepthMaskCache.sigmaKey(normalSigma),
              bgColor,
            );
            final fullKey = (
              cacheKey,
              size.width.round(),
              size.height.round(),
              (dpr * 100).round(),
            );
            _CachedDepthCutoutState.prebakeOffFrame(
              fullKey: fullKey,
              size: size,
              dpr: dpr,
              resource: picture.resource,
              alignment: picture.alignment,
              zoom: picture.zoom,
              backgroundColor: bgColor,
              wallpaperDarkness: darkness,
              blurRadius: settings.blurRadius,
              dimAmount: settings.dimAmount,
              mask: normalMask,
              cover: cover,
              maskTx: -shown.left * cover,
              maskTy: -shown.top * cover,
            );
          }
          return const SizedBox.shrink();
        }
        if (mask == null) {
          return const SizedBox.shrink();
        }
        final shaderMask = ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: _shaderCallbackFor(
            mask,
            cover,
            -shown.left * cover,
            -shown.top * cover,
          ),
          child: const _LockBackdrop(stillOnly: true),
        );
        final cut = wallpaperState.outgoing == null
            ? _CachedDepthCutout(
                cacheKey: (
                  wallpaper,
                  picture.own,
                  picture.resource,
                  picture.alignment,
                  picture.zoom,
                  assignment,
                  settings.blurRadius,
                  settings.dimAmount,
                  widget.spread,
                  _LockDepthMaskCache.generation,
                  _LockDepthMaskCache.sigmaKey(sigma),
                  context.shellColors.background,
                ),
                liveChild: shaderMask,
              )
            : RepaintBoundary(child: shaderMask);
        return IgnorePointer(
          child: client
              ? FadeTransition(opacity: widget.ambient, child: cut)
              : cut,
        );
      },
    );
  }
}

/// Caches the depth-masked foreground cutout as a single [ui.Image] so unlock
/// and ambient transitions draw one direct-draw texture quad instead of
/// falling back out of direct-draw on [BlendMode.dstIn] and allocating a
/// full-screen slice texture on every animated frame.
class _CachedDepthCutout extends StatefulWidget {
  const _CachedDepthCutout({required this.cacheKey, required this.liveChild});

  final Object cacheKey;
  final Widget liveChild;

  @override
  State<_CachedDepthCutout> createState() => _CachedDepthCutoutState();
}

class _CachedDepthCutoutState extends State<_CachedDepthCutout> {
  static const int _maxCached = 2;
  static const int _maxRetries = 10;
  static const Duration _settleDelay = Duration(milliseconds: 120);
  static const Duration _retryDelay = Duration(milliseconds: 60);
  static final Map<Object, ui.Image> _cache = <Object, ui.Image>{};
  static final Set<Object> _baking = <Object>{};
  static final Set<VoidCallback> _listeners = <VoidCallback>{};
  static int _epoch = 0;

  final GlobalKey _boundaryKey = GlobalKey();
  Timer? _timer;
  Object? _activeFullKey;
  bool _postFrameScheduled = false;
  int _retries = 0;

  static void invalidateAll() {
    _epoch += 1;
    final stale = _cache.values.toList(growable: false);
    _cache.clear();
    _baking.clear();
    if (stale.isNotEmpty) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        for (final image in stale) {
          image.dispose();
        }
      });
    }
    _notify();
  }

  static void _notify() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
  }

  static void _disposeLater(ui.Image image) {
    SchedulerBinding.instance.addPostFrameCallback((_) => image.dispose());
  }

  /// Pre-bakes the lock-screen depth cutout off-frame during idle unlocked
  /// startup so the very first lock draws a cached direct-draw [RawImage]
  /// instead of hitting Impeller's [BlendMode.dstIn] slice fallback.
  static void prebakeOffFrame({
    required Object fullKey,
    required Size size,
    required double dpr,
    required WallpaperResource resource,
    required Alignment alignment,
    required double zoom,
    required Color backgroundColor,
    required double wallpaperDarkness,
    required double blurRadius,
    required double dimAmount,
    required ui.Image mask,
    required double cover,
    required double maskTx,
    required double maskTy,
  }) {
    if (_cache.containsKey(fullKey) || _baking.contains(fullKey)) return;
    final pw = (size.width * dpr).round();
    final ph = (size.height * dpr).round();
    if (pw <= 0 || ph <= 0) return;
    final epoch = _epoch;
    _baking.add(fullKey);
    final provider = wallpaperImageProvider(
      resource,
      targetPixelSize: Size(pw.toDouble(), ph.toDouble()),
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        stream.removeListener(listener);
        unawaited(() async {
          try {
            if (epoch != _epoch || _cache.containsKey(fullKey)) return;
            final wp = info.image;
            final bounds = Offset.zero & size;
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.scale(pw / size.width, ph / size.height);
            canvas.saveLayer(bounds, Paint());
            canvas.drawRect(bounds, Paint()..color = backgroundColor);
            if (blurRadius > 0.0) {
              canvas.saveLayer(
                bounds,
                Paint()
                  ..imageFilter = ImageFilter.blur(
                    sigmaX: blurRadius,
                    sigmaY: blurRadius,
                    tileMode: TileMode.clamp,
                  ),
              );
            }
            final src = wallpaperSourceRect(
              imageSize: Size(wp.width.toDouble(), wp.height.toDouble()),
              screenSize: size,
              alignment: alignment,
              zoom: zoom,
            );
            canvas.drawImageRect(
              wp,
              src,
              bounds,
              Paint()..filterQuality = FilterQuality.low,
            );
            if (wallpaperDarkness > 0.0) {
              canvas.drawRect(
                bounds,
                Paint()
                  ..color = ShellMediaColors.darkness.withValues(
                    alpha: wallpaperDarkness,
                  ),
              );
            }
            if (blurRadius > 0.0) {
              canvas.restore();
            }
            if (dimAmount > 0.0) {
              canvas.drawRect(
                bounds,
                Paint()
                  ..color = ShellMediaColors.darkness.withValues(
                    alpha: dimAmount,
                  ),
              );
            }
            final matrix = Matrix4.diagonal3Values(cover, cover, 1.0)
              ..setTranslationRaw(maskTx, maskTy, 0.0);
            canvas.drawRect(
              bounds,
              Paint()
                ..blendMode = BlendMode.dstIn
                ..shader = ImageShader(
                  mask,
                  TileMode.clamp,
                  TileMode.clamp,
                  matrix.storage,
                  filterQuality: FilterQuality.medium,
                ),
            );
            canvas.restore();
            final picture = recorder.endRecording();
            final ui.Image baked;
            try {
              baked = await picture.toImage(pw, ph);
            } finally {
              picture.dispose();
            }
            if (epoch != _epoch || _cache.containsKey(fullKey)) {
              baked.dispose();
              return;
            }
            if (_cache.length >= _maxCached) {
              final oldestKey = _cache.keys.first;
              final oldest = _cache.remove(oldestKey);
              if (oldest != null) _disposeLater(oldest);
            }
            _cache[fullKey] = baked;
            _notify();
          } on Object {
            // Fall back to live ShaderMask if off-frame bake fails.
          } finally {
            info.dispose();
            _baking.remove(fullKey);
          }
        }());
      },
      onError: (_, _) {
        stream.removeListener(listener);
        _baking.remove(fullKey);
      },
    );
    stream.addListener(listener);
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
    if (_cache.containsKey(fullKey) || _baking.contains(fullKey)) return;
    _timer?.cancel();
    if (immediate) {
      if (_postFrameScheduled) return;
      _postFrameScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _postFrameScheduled = false;
        if (!mounted || _activeFullKey != fullKey) return;
        unawaited(_bake(fullKey, dpr));
      });
      return;
    }
    _timer = Timer(_settleDelay, () => unawaited(_bake(fullKey, dpr)));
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
        _CachedBlurredBackdropState._countLoadedImages(renderObject) < 1) {
      _scheduleRetry(fullKey, dpr);
      return;
    }
    final epoch = _epoch;
    _baking.add(fullKey);
    try {
      final image = await renderObject.toImage(pixelRatio: dpr);
      if (epoch != _epoch || _cache.containsKey(fullKey)) {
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
      // Leave live ShaderMask active if offscreen capture fails.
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
        return RepaintBoundary(key: _boundaryKey, child: widget.liveChild);
      },
    );
  }
}

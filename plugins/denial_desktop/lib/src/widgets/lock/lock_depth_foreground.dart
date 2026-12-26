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

  static int _sigmaKey(double sigma) => (sigma * 1000).round();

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
    final assignment = ref.watch(
      wallpaperControllerProvider.select((state) => state.assignment),
    );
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
          if (settings.blurRadius > 0.0) {
            _LockDepthMaskCache.maskFor(source, settings.blurRadius / cover);
          }
          return const SizedBox.shrink();
        }
        if (mask == null) {
          return const SizedBox.shrink();
        }
        final cut = RepaintBoundary(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: _shaderCallbackFor(
              mask,
              cover,
              -shown.left * cover,
              -shown.top * cover,
            ),
            child: const _LockBackdrop(stillOnly: true),
          ),
        );
        return IgnorePointer(
          child: client
              ? FadeTransition(opacity: widget.ambient, child: cut)
              : cut,
        );
      },
    );
  }
}

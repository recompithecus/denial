part of 'system_tray_module.dart';

@immutable
class SystemTrayIconRequest {
  const SystemTrayIconRequest({
    required this.iconName,
    required this.iconThemePath,
  });

  final String iconName;
  final String iconThemePath;

  @override
  bool operator ==(Object other) {
    return other is SystemTrayIconRequest &&
        other.iconName == iconName &&
        other.iconThemePath == iconThemePath;
  }

  @override
  int get hashCode => Object.hash(iconName, iconThemePath);
}

const int _maxResolvedTrayIconPaths = 256;
const int _resolveTrayIconOperation = 1;

final _systemTrayIconResolverProvider = Provider<_SystemTrayIconResolver>((
  ref,
) {
  final resolver = _SystemTrayIconResolver(
    environment: ref.watch(runtimePathsProvider).environment,
  );
  ref.onDispose(resolver.dispose);
  return resolver;
});

final systemTrayIconPathProvider =
    FutureProvider.family<String?, SystemTrayIconRequest>(
      (ref, request) =>
          ref.watch(_systemTrayIconResolverProvider).resolve(request),
      isAutoDispose: true,
    );

class _SystemTrayIconResolver {
  _SystemTrayIconResolver({required Map<String, String> environment})
    : _environment = Map<String, String>.of(environment),
      _worker = BackgroundWorker(
        entrypoint: _runSystemTrayIconResolver,
        debugName: 'denial-system-tray-icon-resolver',
      );

  final Map<String, String> _environment;
  final BackgroundWorker _worker;

  Future<String?> resolve(SystemTrayIconRequest request) async {
    try {
      return await _worker.invoke<String?>(
        operation: _resolveTrayIconOperation,
        payload: <Object?>[
          _environment,
          request.iconName,
          request.iconThemePath,
        ],
        decode: (response) => response as String?,
      );
    } on Object {
      return null;
    }
  }

  void dispose() {
    unawaited(_worker.close());
  }
}

@pragma('vm:entry-point')
void _runSystemTrayIconResolver(List<SendPort> bootstrap) {
  DesktopAppsRepository? repository;
  final resolved = <(String, String), String>{};
  serveBackgroundWorker(bootstrap, (operation, payload) {
    if (operation != _resolveTrayIconOperation ||
        payload is! List<Object?> ||
        payload.length != 3 ||
        payload[0] is! Map ||
        payload[1] is! String ||
        payload[2] is! String) {
      throw ArgumentError.value(payload, 'payload');
    }
    repository ??= DesktopAppsRepository(
      paths: RuntimePaths(
        environment: Map<String, String>.from(payload[0]! as Map),
      ),
    );
    final iconName = payload[1]! as String;
    final iconThemePath = payload[2]! as String;
    final key = (iconName, iconThemePath);
    final path =
        resolved.remove(key) ??
        repository!.resolveTrayIcon(
          iconName: iconName,
          iconThemePath: iconThemePath,
        );
    // Only found icons are remembered. An app may write its icon file after
    // it announces the name, or an icon theme may arrive later: a miss
    // remembered for the session would leave that app's icon blank until
    // the shell restarts.
    if (path != null) {
      resolved[key] = path;
      if (resolved.length > _maxResolvedTrayIconPaths) {
        resolved.remove(resolved.keys.first);
      }
    }
    return path;
  });
}

class _SystemTrayIcon extends ConsumerWidget {
  const _SystemTrayIcon({required this.item});

  final SystemTrayItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String? path;
    if (item.iconName.isNotEmpty) {
      path = ref
          .watch(
            systemTrayIconPathProvider(
              SystemTrayIconRequest(
                iconName: item.iconName,
                iconThemePath: item.iconThemePath,
              ),
            ),
          )
          .value;
    }
    if (path != null) {
      return AppIconImage(iconPath: path);
    }
    final pixmap = item.iconPixmap;
    return pixmap == null
        ? const AppIconImage(iconPath: null)
        : _RawTrayIcon(pixmap: pixmap);
  }
}

class _RawTrayIcon extends StatefulWidget {
  const _RawTrayIcon({required this.pixmap});

  final SystemTrayIconPixmap pixmap;

  @override
  State<_RawTrayIcon> createState() => _RawTrayIconState();
}

class _RawTrayIconState extends State<_RawTrayIcon> {
  ui.Image? _decoded;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  @override
  void didUpdateWidget(covariant _RawTrayIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pixmap.width != widget.pixmap.width ||
        oldWidget.pixmap.height != widget.pixmap.height ||
        !listEquals(oldWidget.pixmap.rgba, widget.pixmap.rgba)) {
      unawaited(_decode());
    }
  }

  Future<void> _decode() async {
    final generation = ++_generation;
    final pixmap = widget.pixmap;
    if (pixmap.width <= 0 ||
        pixmap.height <= 0 ||
        pixmap.width > 512 ||
        pixmap.height > 512 ||
        pixmap.rgba.length != pixmap.width * pixmap.height * 4 ||
        pixmap.rgba.length > 512 * 1024) {
      _replace(null, generation);
      return;
    }
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? decoded;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(pixmap.rgba);
      descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: pixmap.width,
        height: pixmap.height,
        rowBytes: pixmap.width * 4,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      codec = await descriptor.instantiateCodec();
      decoded = (await codec.getNextFrame()).image;
    } on Object {
      decoded?.dispose();
      decoded = null;
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
    _replace(decoded, generation);
  }

  void _replace(ui.Image? image, int generation) {
    if (!mounted || generation != _generation) {
      image?.dispose();
      return;
    }
    final previous = _decoded;
    setState(() => _decoded = image);
    previous?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decoded = _decoded;
    return decoded == null
        ? const AppIconImage(iconPath: null)
        : RawImage(
            image: decoded,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          );
  }

  @override
  void dispose() {
    _generation += 1;
    _decoded?.dispose();
    super.dispose();
  }
}

String _statusSemantics(SystemTrayStatus status) => switch (status) {
  SystemTrayStatus.passive => 'Passive',
  SystemTrayStatus.active => 'Active',
  SystemTrayStatus.needsAttention => 'Needs attention',
};

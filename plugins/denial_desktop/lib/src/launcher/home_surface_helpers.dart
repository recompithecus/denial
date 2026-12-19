part of 'home_surface.dart';

/// Tickers that run whatever [TickerMode] says.
class _UnmutedTickers implements TickerProvider {
  const _UnmutedTickers();

  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}

/// A double tap on home's empty background locks the device and blanks the
/// screen.
class _BackgroundTaps {
  _BackgroundTaps({required this.onDoubleTap});

  final VoidCallback onDoubleTap;

  static const Duration _maxTapDuration = Duration(milliseconds: 260);
  static const Duration _maxInterval = Duration(milliseconds: 360);
  static const double _moveTolerance = 18;
  static const double _distanceTolerance = 72;

  Offset? _start;
  Duration? _startTime;
  bool _valid = false;
  Offset? _lastTap;
  Duration? _lastTapTime;
  DateTime _lastFired = DateTime.fromMillisecondsSinceEpoch(0);

  void down(PointerDownEvent event, {required bool onBackground}) {
    _start = event.position;
    _startTime = event.timeStamp;
    _valid = onBackground;
  }

  void move(PointerMoveEvent event) {
    final start = _start;
    if (start != null && (event.position - start).distance > _moveTolerance) {
      _valid = false;
    }
  }

  void up(PointerUpEvent event) {
    final startTime = _startTime;
    final isTap =
        _valid &&
        startTime != null &&
        event.timeStamp - startTime <= _maxTapDuration;
    _start = null;
    _startTime = null;
    _valid = false;
    if (!isTap) {
      _lastTap = null;
      _lastTapTime = null;
      return;
    }
    final lastTap = _lastTap;
    final lastTime = _lastTapTime;
    if (lastTap != null &&
        lastTime != null &&
        event.timeStamp - lastTime <= _maxInterval &&
        (event.position - lastTap).distance <= _distanceTolerance) {
      _lastTap = null;
      _lastTapTime = null;
      final now = DateTime.now();
      if (now.difference(_lastFired) >= const Duration(seconds: 1)) {
        _lastFired = now;
        onDoubleTap();
      }
      return;
    }
    _lastTap = event.position;
    _lastTapTime = event.timeStamp;
  }

  void reset() {
    _start = null;
    _startTime = null;
    _valid = false;
  }
}

/// The name a new folder of [apps] starts with: the Freedesktop main
/// category they share, or the default name.
String _folderNameFor(AppLocalizations l10n, List<HomeGridItem> apps) {
  Set<String> categoriesOf(HomeGridItem app) => {
    for (final category in [
      ...?app.app?.categories,
      ...?app.localApp?.categories,
    ])
      category.toLowerCase(),
  };
  final shared = apps.map(categoriesOf).reduce((a, b) => a.intersection(b));
  // Freedesktop main categories, most specific first.
  final names = <String, String>{
    'game': l10n.homeFolderGames,
    'development': l10n.homeFolderDevelopment,
    'graphics': l10n.homeFolderGraphics,
    'audiovideo': l10n.homeFolderMedia,
    'audio': l10n.homeFolderMedia,
    'video': l10n.homeFolderMedia,
    'office': l10n.homeFolderOffice,
    'network': l10n.homeFolderInternet,
    'education': l10n.homeFolderEducation,
    'science': l10n.homeFolderScience,
    'settings': l10n.homeFolderSettings,
    'system': l10n.homeFolderSystem,
    'utility': l10n.homeFolderUtilities,
  };
  for (final MapEntry(key: category, value: name) in names.entries) {
    if (shared.contains(category)) return name;
  }
  return l10n.homeFolderDefaultName;
}

/// The menu of [app] in the drawer, at [position]: the catalog's menu at
/// finger size, with Add to home while home lacks the app.
void _showDrawerAppMenu(
  WidgetRef ref,
  BuildContext context,
  HomeGridItem app,
  Offset position, {
  required int? pageSize,
  required ValueNotifier<AppUndo?> undo,
  required VoidCallback closeDrawer,
}) {
  final name = HomeAppTile.nameOf(context, app);
  final grid = ref.read(homeGridControllerProvider).value;
  final added = context.l10n.homeAppMenuAddedToHome(name);
  unawaited(
    showDesktopAppMenu(
      ref,
      app: app.app,
      name: name,
      position: position,
      undo: undo,
      onDismissLauncher: closeDrawer,
      metrics: AppMenuMetrics.phone,
      onAddToHome: grid == null || grid.holds(app.id) || pageSize == null
          ? null
          : () {
              if (ref
                  .read(homeGridControllerProvider.notifier)
                  .addToHome(app.id, pageSize)) {
                undo.value = AppUndo(added);
              }
            },
    ),
  );
}

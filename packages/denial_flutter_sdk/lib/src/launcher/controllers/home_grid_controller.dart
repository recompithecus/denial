import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../local_apps/local_flutter_application.dart';
import '../../platform/denial_bridge_provider.dart';
import '../launcher_providers.dart';
import '../models/desktop_app.dart';
import '../models/home_grid_item.dart';
import '../repositories/desktop_apps_repository.dart';
import '../repositories/home_layout_repository.dart';
import '../services/app_launcher.dart';
import 'home_grid_layout.dart';
import 'home_grid_removal.dart';
import 'home_grid_restore.dart';
import 'home_grid_state.dart';
import 'home_orientation_layouts.dart';

final desktopAppsRepositoryProvider = Provider<DesktopAppsRepository>((ref) {
  return DesktopAppsRepository(paths: ref.watch(runtimePathsProvider));
});

final homeLayoutRepositoryProvider = Provider<HomeLayoutRepository>((ref) {
  return HomeLayoutRepository(paths: ref.watch(runtimePathsProvider));
});

final appLauncherProvider = Provider<AppLauncher>((ref) {
  return AppLauncher(bridge: ref.watch(denialBridgeProvider));
});

final homeGridControllerProvider =
    AsyncNotifierProvider<HomeGridController, HomeGridState>(
      HomeGridController.new,
    );

class HomeGridController extends AsyncNotifier<HomeGridState> {
  static const Duration _periodicRefreshInterval = Duration(minutes: 5);
  static const Duration _visibleRefreshMinInterval = Duration(seconds: 45);
  static const Duration _filesystemRefreshDebounce = Duration(
    milliseconds: 200,
  );

  Timer? _desktopRefreshTimer;
  Timer? _activationRefreshTimer;
  Timer? _filesystemRefreshTimer;
  DesktopAppsWatcher? _desktopAppsWatcher;
  DateTime? _lastDesktopRefresh;
  bool _desktopRefreshInFlight = false;
  bool _desktopRefreshTriggersStarted = false;
  bool _desktopAppsDirty = false;
  bool _launcherActive = true;
  int _buildGeneration = 0;

  /// The orientation the slots are laid out for; null while they belong to
  /// whichever orientation the grid shows first.
  HomeOrientation? _orientation;

  /// Every orientation's saved layout, the shown one as of its last save.
  HomeOrientationLayouts _layouts = HomeOrientationLayouts();

  /// Pages the user made in each orientation.
  Map<HomeOrientation, int> _pages = {};

  /// Every app home has seen ([HomeSavedLayouts.seen]).
  Set<String> _seen = {};

  /// The cells of one page, as of the last [arrange].
  int? _pageSize;

  @override
  Future<HomeGridState> build() async {
    final generation = ++_buildGeneration;
    _desktopRefreshTimer = null;
    _activationRefreshTimer = null;
    _filesystemRefreshTimer = null;
    _desktopAppsWatcher = null;
    _lastDesktopRefresh = null;
    _desktopRefreshInFlight = false;
    _desktopRefreshTriggersStarted = false;
    _desktopAppsDirty = false;
    _launcherActive = true;
    ref.onDispose(() {
      if (_buildGeneration == generation) {
        _buildGeneration++;
      }
      _activationRefreshTimer?.cancel();
      _activationRefreshTimer = null;
      _desktopRefreshTimer?.cancel();
      _desktopRefreshTimer = null;
      _filesystemRefreshTimer?.cancel();
      _filesystemRefreshTimer = null;
      unawaited(_desktopAppsWatcher?.dispose());
      _desktopAppsWatcher = null;
      _desktopRefreshTriggersStarted = false;
    });
    final appsRepository = ref.watch(desktopAppsRepositoryProvider);
    final layoutRepository = ref.watch(homeLayoutRepositoryProvider);
    final localApps = ref
        .watch(localFlutterApplicationRegistryProvider)
        .applications
        .toList(growable: false);
    try {
      final apps = await _loadApplications(appsRepository, reason: 'initial');
      final saved = await layoutRepository.readSavedLayouts();
      // Portrait first, which is where a phone starts.
      final orientation = HomeOrientation.values
          .where(saved.layouts.containsKey)
          .firstOrNull;
      final savedLayout = orientation == null
          ? saved.unassigned
          : saved.layouts[orientation];
      final catalog = HomeGridRestore.catalogItems(apps, localApps);
      // A file from before home kept the apps it has seen held every app
      // and the clock, as home put each missing one back; that happens one
      // last time, so its layout shows as it did.
      final legacy = saved.seen == null;
      final restored = HomeGridRestore.placeNewApps(
        HomeGridRestore.restoreSlots(savedLayout, {
          ...catalog,
          HomeGridItem.clockId: HomeGridItem.clock(),
        }, placeMissing: legacy),
        catalog,
        saved.seen ?? const {},
        add: saved.addNewApps,
      );
      final slots = restored.slots;
      final loaded = _reachable(
        HomeGridState(
          slots: slots,
          catalog: catalog.values.toList(growable: false),
          pages: orientation == null ? 0 : saved.pages[orientation] ?? 0,
          drawer: saved.drawer,
          sharedBottomRow: saved.sharedBottomRow,
          addNewApps: saved.addNewApps,
        ),
      );
      if (!_isBuildActive(generation)) {
        return loaded;
      }
      _orientation = orientation;
      _layouts = HomeOrientationLayouts(saved.layouts);
      _pages = {...saved.pages};
      _seen = restored.seen;
      _lastDesktopRefresh = DateTime.now();
      if (legacy ||
          !setEquals(saved.seen, _seen) ||
          !_sameLayout(savedLayout, _layoutOf(slots))) {
        _save(slots, state: loaded);
      }
      unawaited(_startDesktopRefreshTriggers(generation, appsRepository));
      return loaded;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> refreshDesktopApps({String reason = 'manual'}) async {
    if (state.asData?.value == null) {
      return;
    }

    if (!_launcherActive && reason != 'manual') {
      return;
    }

    final lastRefresh = _lastDesktopRefresh;
    if (reason == 'launcher-visible' &&
        lastRefresh != null &&
        // A complete watcher already reports every top-level change, so
        // returning home spends no isolate rescanning unchanged entries.
        ((_desktopAppsWatcher?.complete ?? false) ||
            DateTime.now().difference(lastRefresh) <
                _visibleRefreshMinInterval)) {
      return;
    }

    if (_desktopRefreshInFlight) {
      return;
    }

    final generation = _buildGeneration;
    _desktopAppsDirty = false;
    _desktopRefreshInFlight = true;
    try {
      final apps = await _loadApplications(
        ref.read(desktopAppsRepositoryProvider),
        reason: reason,
      );
      if (!_isBuildActive(generation)) {
        return;
      }
      _lastDesktopRefresh = DateTime.now();
      final current = state.asData?.value;
      if (current == null) {
        return;
      }

      final currentApps = _appsByGridId(current.apps);
      final refreshedApps = _appsByGridId(apps.map(HomeGridItem.app));

      final addedIds = refreshedApps.keys
          .where((id) => !currentApps.containsKey(id))
          .toList(growable: false);
      final removedIds = currentApps.keys
          .where((id) => !refreshedApps.containsKey(id))
          .toList(growable: false);
      final updatedIds = refreshedApps.keys
          .where(
            (id) =>
                currentApps.containsKey(id) &&
                !_sameDesktopApp(currentApps[id]!, refreshedApps[id]!),
          )
          .toList(growable: false);

      if (addedIds.isEmpty && removedIds.isEmpty && updatedIds.isEmpty) {
        return;
      }

      final localApps = ref
          .read(localFlutterApplicationRegistryProvider)
          .applications;
      final catalog = HomeGridRestore.catalogItems(apps, localApps);
      final refreshed = HomeGridRestore.placeNewApps(
        HomeGridRestore.refreshSlots(current.slots, catalog),
        catalog,
        _seen,
        add: current.addNewApps,
      );
      _seen = refreshed.seen;
      _emit(
        current.copyWith(
          slots: refreshed.slots,
          catalog: catalog.values.toList(growable: false),
        ),
      );
    } finally {
      if (_isBuildActive(generation)) {
        _desktopRefreshInFlight = false;
        if (_desktopAppsDirty && _launcherActive) {
          _scheduleFilesystemRefresh();
        }
      }
    }
  }

  void setLauncherActive(bool active) {
    if (_launcherActive == active) {
      return;
    }

    _launcherActive = active;
    _activationRefreshTimer?.cancel();
    _activationRefreshTimer = null;
    if (active) {
      if (_desktopAppsDirty) {
        _scheduleFilesystemRefresh();
        return;
      }
      final generation = _buildGeneration;
      _activationRefreshTimer = Timer(const Duration(milliseconds: 750), () {
        if (!_isBuildActive(generation)) {
          return;
        }
        _activationRefreshTimer = null;
        unawaited(refreshDesktopApps(reason: 'launcher-visible'));
      });
    }
  }

  Future<void> _startDesktopRefreshTriggers(
    int generation,
    DesktopAppsRepository repository,
  ) async {
    try {
      if (_desktopRefreshTriggersStarted) {
        return;
      }
      _desktopRefreshTriggersStarted = true;
      _desktopRefreshTimer = Timer.periodic(_periodicRefreshInterval, (_) {
        if (!_isBuildActive(generation) || !_launcherActive) {
          return;
        }
        unawaited(refreshDesktopApps(reason: 'timer'));
      });
      final watcher = await repository.watchApplications(
        onChanged: () {
          if (!_isBuildActive(generation)) {
            return;
          }
          _desktopAppsDirty = true;
          if (_launcherActive) {
            _scheduleFilesystemRefresh();
          }
        },
      );
      if (!_isBuildActive(generation) || !_desktopRefreshTriggersStarted) {
        await watcher.dispose();
        return;
      }
      _desktopAppsWatcher = watcher;
    } on Object {
      // Filesystem notifications are best effort. Keep the periodic timer as
      // the fallback when the platform cannot establish a watcher.
    }
  }

  void _scheduleFilesystemRefresh() {
    _filesystemRefreshTimer?.cancel();
    _filesystemRefreshTimer = Timer(_filesystemRefreshDebounce, () {
      _filesystemRefreshTimer = null;
      unawaited(refreshDesktopApps(reason: 'filesystem'));
    });
  }

  bool _isBuildActive(int generation) =>
      ref.mounted && generation == _buildGeneration;

  Future<List<DesktopApp>> _loadApplications(
    DesktopAppsRepository repository, {
    required String reason,
  }) {
    return Isolate.run(
      repository.loadApplications,
      debugName: 'denia-launcher-desktop-$reason',
    );
  }

  /// The orientation the grid shows, null before it first lays out.
  HomeOrientation? get orientation => _orientation;

  /// Lays the grid out for [orientation], in pages of [pageSize]: its saved
  /// layout, or the shown one reflowed into the new pages when it has none.
  void arrange(HomeOrientation orientation, int pageSize) {
    _pageSize = pageSize;
    final current = state.asData?.value;
    final shown = _orientation;
    if (current == null || orientation == shown) {
      return;
    }
    _orientation = orientation;
    if (shown == null) {
      // The slots are this orientation's layout from now on.
      _save(current.slots);
      return;
    }

    _layouts.update(shown, _layoutOf(current.slots));
    _pages[shown] = current.pages;
    final saved = _layouts[orientation];
    // Both orientations hold the items home holds, each arranged its own way.
    final slots = saved == null
        ? HomeGridLayout.reflowSlots(current.slots, pageSize)
        : HomeGridRestore.restoreSlots(
            saved,
            HomeGridRestore.itemsOn(current.slots),
            placeMissing: true,
          );
    _emit(current.copyWith(slots: slots, pages: _pages[orientation] ?? 0));
  }

  /// Moves items the bottom row's rules leave out, once the grid knows its
  /// rows ([HomeGridLayout.rows]).
  void conform() {
    _update((slots) {
      final next = HomeGridLayout.conform(slots);
      return identical(next, slots) ? null : next;
    });
  }

  /// Adds an empty page after the last.
  void addPage(int pageSize) {
    final current = state.asData?.value;
    if (current == null) return;
    final pages =
        HomeGridLayout.pageCount(current.slots, pageSize, current.pages) + 1;
    _emit(current.copyWith(pages: pages));
  }

  /// Removes [page]; its items move to the next free cells.
  void removePage(int page, int pageSize) {
    final current = state.asData?.value;
    if (current == null) return;
    final count = HomeGridLayout.pageCount(
      current.slots,
      pageSize,
      current.pages,
    );
    if (count <= 1 || page < 0 || page >= count) return;
    final slots = HomeGridLayout.removePage(current.slots, page, pageSize);
    _emit(
      current.copyWith(
        slots: slots,
        pages: count - 1,
        page: current.page.clamp(0, count - 2),
      ),
    );
  }

  /// Turns the drawer on or off. With some apps off home, or new apps
  /// kept off it, the drawer is their only way in: it turns off only with
  /// [putBack], which puts those apps on home after its last item and adds
  /// new apps from then on. Without [putBack] it stays on, and the result
  /// says the choice is needed.
  HomeDrawerChange setDrawer(bool drawer, {bool putBack = false}) {
    final current = state.asData?.value;
    if (current == null || current.drawer == drawer) {
      return HomeDrawerChange.done;
    }
    final next = current.copyWith(drawer: drawer);
    if (next.everyAppReachable) {
      _emit(next);
      return HomeDrawerChange.done;
    }
    if (!putBack) return HomeDrawerChange.needsPutBack;
    var slots = current.slots;
    for (final app in current.appsOffHome) {
      slots = HomeGridLayout.placeItemAfter(slots, slots.length, app);
    }
    _emit(next.copyWith(slots: slots, addNewApps: true));
    return HomeDrawerChange.done;
  }

  /// Whether apps installed later go on home. Off with the drawer off turns
  /// the drawer on, where those apps are; the result says whether it did.
  bool setAddNewApps(bool add) {
    final current = state.asData?.value;
    if (current == null || current.addNewApps == add) return false;
    return _emit(current.copyWith(addNewApps: add)).drawer && !current.drawer;
  }

  /// Takes the app, folder or widget with [id] off home; it stays in the
  /// catalog. With the drawer off, the drawer turns on, so the app stays
  /// reachable. Null when home does not hold it.
  HomeRemoval? removeFromHome(String id) {
    final current = state.asData?.value;
    if (current == null) return null;
    final removed = HomeGridRemoval.remove(current.slots, id);
    if (removed == null) return null;
    final shown = _emit(current.copyWith(slots: removed.slots));
    return shown.drawer && !current.drawer
        ? removed.removal.withDrawerTurnedOn()
        : removed.removal;
  }

  /// Puts back what [removal] took off home, with the apps the catalog
  /// still has, where each orientation had it: the shown one where it last
  /// had it (the removal's place when it never laid it out), the others
  /// through [HomeOrientationLayouts]. The drawer goes off again when the
  /// removal turned it on. [pageSize] defaults to the shown pages'.
  void undoRemoval(HomeRemoval removal, [int? pageSize]) {
    final current = state.asData?.value;
    if (current == null) return;
    final catalog = {for (final app in current.apps) app.id};
    final item = removal.item;
    final apps = [
      for (final app in item.apps)
        if (catalog.contains(app.id)) app,
    ];
    final HomeGridItem? kept = item.isFolder
        ? HomeGridLayout.folderOrSingleApp(item.id, item.folderName!, apps)
        : item.isApp && apps.isEmpty
        ? null
        : item;
    if (kept == null) return;
    final slots = HomeGridRemoval.putBack(
      current.slots,
      _shownPlace(removal, kept),
      pageSize ??
          _pageSize ??
          HomeGridLayout.columns * math.max(1, HomeGridLayout.rows),
    );
    if (slots == null) return;
    _emit(
      current.copyWith(
        slots: slots,
        drawer: removal.drawerTurnedOn ? false : null,
      ),
    );
  }

  /// [kept], [removal]'s item, at the place the shown orientation had it,
  /// which differs from the removal's when the removal was made in the
  /// other orientation.
  HomeRemoval _shownPlace(HomeRemoval removal, HomeGridItem kept) {
    final item = removal.item;
    final key = item.isFolder ? item.folderApps.firstOrNull?.id : item.id;
    final orientation = _orientation;
    final place = orientation == null || key == null
        ? null
        : _layouts.placeOf(orientation, key);
    if (place == null) {
      return HomeRemoval(
        item: kept,
        index: removal.index,
        folderId: removal.folderId,
        folderName: removal.folderName,
        folderPosition: removal.folderPosition,
      );
    }
    return item.isFolder
        ? HomeRemoval(item: kept, index: place.index)
        : HomeRemoval(
            item: kept,
            index: place.index,
            folderId: place.folderId,
            folderName: place.folderName,
            folderPosition: place.folderPosition,
          );
  }

  /// Puts the catalog app with [id] on home, in the first free cell of the
  /// shown page or after it. Each other orientation puts it where it last
  /// had it, else in its first free cell ([HomeOrientationLayouts]). False
  /// when home already holds it or the catalog has no such app.
  bool addToHome(String id, int pageSize) {
    final current = state.asData?.value;
    if (current == null || current.holds(id)) return false;
    final app = current.apps.where((app) => app.id == id).firstOrNull;
    if (app == null) return false;
    final cell = HomeGridLayout.freeCellNear(
      current.slots,
      current.page * pageSize,
      pageSize,
    );
    _emit(
      current.copyWith(
        slots: HomeGridLayout.ensureListLength([...current.slots], cell + 1)
          ..[cell] = app,
      ),
    );
    return true;
  }

  /// Shares the first page's bottom row; items in the other pages' bottom
  /// rows move up to free cells.
  void setSharedBottomRow(bool shared) {
    final current = state.asData?.value;
    if (current == null || current.sharedBottomRow == shared) return;
    HomeGridLayout.sharedBottomRow = shared;
    final slots = HomeGridLayout.conform(current.slots);
    _emit(current.copyWith(slots: slots, sharedBottomRow: shared));
  }

  void setPage(int page) {
    final current = state.asData?.value;
    if (current == null || current.page == page) {
      return;
    }

    state = AsyncData(current.copyWith(page: page));
  }

  bool canMoveSlot(int fromIndex, int toIndex, int pageSize) {
    final slots = state.asData?.value.slots;
    return slots != null &&
        HomeGridLayout.canMoveSlot(slots, fromIndex, toIndex, pageSize);
  }

  void moveSlot(int fromIndex, int toIndex, int pageSize) {
    _update(
      (slots) => HomeGridLayout.moveSlot(slots, fromIndex, toIndex, pageSize),
    );
  }

  bool canResizeSlot(
    int index,
    int anchor,
    int colSpan,
    int rowSpan,
    int pageSize,
  ) {
    final slots = state.asData?.value.slots;
    return slots != null &&
        HomeGridLayout.canResizeSlot(
          slots,
          index,
          anchor,
          colSpan,
          rowSpan,
          pageSize,
        );
  }

  void resizeSlot(
    int index,
    int anchor,
    int colSpan,
    int rowSpan,
    int pageSize,
  ) {
    _update(
      (slots) => HomeGridLayout.resizeSlot(
        slots,
        index,
        anchor,
        colSpan,
        rowSpan,
        pageSize,
      ),
    );
  }

  bool canMerge(int fromIndex, int targetIndex) {
    final slots = state.asData?.value.slots;
    return slots != null &&
        HomeGridLayout.canMerge(slots, fromIndex, targetIndex);
  }

  /// Drops the app at [fromIndex] on the app or folder at [targetIndex]. A
  /// new folder is named [folderName].
  void merge(int fromIndex, int targetIndex, {required String folderName}) {
    _update(
      (slots) => HomeGridLayout.merge(
        slots,
        fromIndex,
        targetIndex,
        folderId: HomeGridLayout.newFolderId(slots),
        folderName: folderName,
      ),
    );
  }

  void moveOutOfFolder(
    int folderIndex,
    String appId,
    int toIndex,
    int pageSize,
  ) {
    _update(
      (slots) => HomeGridLayout.moveOutOfFolder(
        slots,
        folderIndex,
        appId,
        toIndex,
        pageSize,
      ),
    );
  }

  void moveFromFolderInto(
    int folderIndex,
    String appId,
    int targetIndex, {
    required String folderName,
  }) {
    _update(
      (slots) => HomeGridLayout.moveFromFolderInto(
        slots,
        folderIndex,
        appId,
        targetIndex,
        folderId: HomeGridLayout.newFolderId(slots),
        folderName: folderName,
      ),
    );
  }

  void reorderFolder(int folderIndex, String appId, int position) {
    _update(
      (slots) =>
          HomeGridLayout.reorderFolder(slots, folderIndex, appId, position),
    );
  }

  void renameFolder(int folderIndex, String name) {
    _update((slots) => HomeGridLayout.renameFolder(slots, folderIndex, name));
  }

  /// Applies one layout operation and saves its result; a null result is a
  /// change that was not possible.
  void _update(List<HomeGridItem?>? Function(List<HomeGridItem?> slots) edit) {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    final slots = edit(current.slots);
    if (slots == null) {
      return;
    }
    _emit(current.copyWith(slots: slots));
  }

  /// [next] with the drawer on when only the drawer can reach some app:
  /// home never has to hold an app, and no app is ever out of reach.
  static HomeGridState _reachable(HomeGridState next) =>
      next.everyAppReachable ? next : next.copyWith(drawer: true);

  /// Shows [next], kept reachable, and saves it.
  HomeGridState _emit(HomeGridState next) {
    final shown = _reachable(next);
    state = AsyncData(shown);
    _save(shown.slots, state: shown);
    return shown;
  }

  /// Saves [slots] as the shown orientation's layout, beside the others,
  /// with the pages and choices of [state] (the current one by default).
  void _save(List<HomeGridItem?> slots, {HomeGridState? state}) {
    final shown = state ?? this.state.asData?.value;
    final layout = _layoutOf(slots);
    final orientation = _orientation;
    if (orientation != null) {
      _layouts.update(orientation, layout);
      if (shown != null) _pages[orientation] = shown.pages;
    }
    unawaited(
      ref
          .read(homeLayoutRepositoryProvider)
          .saveLayouts(
            HomeSavedLayouts(
              layouts: orientation == null ? const {} : _layouts.all,
              unassigned: orientation == null ? layout : null,
              pages: {
                for (final MapEntry(:key, :value) in _pages.entries)
                  if (value > 0) key: value,
              },
              drawer: shown?.drawer ?? false,
              sharedBottomRow: shown?.sharedBottomRow ?? false,
              addNewApps: shown?.addNewApps ?? true,
              seen: {..._seen},
            ),
          ),
    );
  }
}

List<HomeLayoutSlot?> _layoutOf(List<HomeGridItem?> slots) => [
  for (final slot in slots) slot == null ? null : HomeLayoutSlot.of(slot),
];

Map<String, DesktopApp> _appsByGridId(Iterable<HomeGridItem> items) {
  return <String, DesktopApp>{for (final item in items) item.id: ?item.app};
}

bool _sameDesktopApp(DesktopApp a, DesktopApp b) {
  if (a.id != b.id ||
      a.name != b.name ||
      a.exec != b.exec ||
      a.desktopPath != b.desktopPath ||
      a.icon != b.icon ||
      a.iconPath != b.iconPath ||
      a.startupWmClass != b.startupWmClass ||
      a.genericName != b.genericName ||
      a.categories.length != b.categories.length ||
      a.keywords.length != b.keywords.length) {
    return false;
  }

  for (var index = 0; index < a.categories.length; index += 1) {
    if (a.categories[index] != b.categories[index]) {
      return false;
    }
  }
  for (var index = 0; index < a.keywords.length; index += 1) {
    if (a.keywords[index] != b.keywords[index]) {
      return false;
    }
  }
  return true;
}

/// Whether [saved] and [layout] place the same items in the same cells.
bool _sameLayout(List<HomeLayoutSlot?>? saved, List<HomeLayoutSlot?> layout) {
  if (saved == null || saved.length != layout.length) return false;
  for (var index = 0; index < layout.length; index += 1) {
    final a = saved[index];
    final b = layout[index];
    if (a == null || b == null) {
      if (a != b) return false;
      continue;
    }
    if (a.id != b.id ||
        a.colSpan != b.colSpan ||
        a.rowSpan != b.rowSpan ||
        a.name != b.name ||
        !listEquals(a.children, b.children)) {
      return false;
    }
  }
  return true;
}

/// What turning the drawer off did.
enum HomeDrawerChange {
  done,

  /// Some apps are reachable only through the drawer: it stays on until
  /// the user chooses to put them on home.
  needsPutBack,
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show hapticsServiceProvider;

import 'app_menu_actions.dart';
import 'app_menu_style.dart';
import 'home_app_menu_geometry.dart';
import 'home_drag_controller.dart';
import 'home_grid_geometry.dart';
import 'home_interactions.dart';
import 'home_launch.dart';
import 'widgets/home_app_menu_layer.dart';

/// What home gives its app menu.
abstract interface class HomeAppMenuHost {
  WidgetRef get ref;
  BuildContext get context;
  HomeDragController get drag;
  HomeFolderController get folders;
  HomeGridGeometry? get geometry;
  HomeGridState? get grid;
  HomeGridController get gridController;
  void launch(HomeGridItem app, Rect iconRect);
}

enum HomeAppMenuPhase {
  open,

  /// A drag took the icon: the menu fades out.
  handOff,

  /// The menu shrinks back into the icon.
  closing,
}

/// The app held on home and its menu.
@immutable
class HomeAppMenu {
  const HomeAppMenu({
    required this.item,
    required this.index,
    required this.inFolder,
    required this.tileRect,
    this.options,
    this.details = DesktopAppDetails.none,
    this.armed = false,
    this.phase = HomeAppMenuPhase.open,
  });

  final HomeGridItem item;

  /// The app's grid anchor, or its folder's.
  final int index;
  final bool inFolder;

  /// The app's tile, in global coordinates.
  final Rect tileRect;

  /// Null while the app's desktop entry is read.
  final List<AppMenuOption>? options;
  final DesktopAppDetails details;

  /// Uninstall was tapped once.
  final bool armed;
  final HomeAppMenuPhase phase;

  /// The icon lifted out of the tile.
  Rect get liftedRect {
    final icon = HomeTileMetrics.iconRectIn(tileRect);
    return Rect.fromCenter(
      center: icon.center,
      width: icon.width * HomeAppMenuController.liftScale,
      height: icon.height * HomeAppMenuController.liftScale,
    );
  }

  /// The tile's icon and label, which the menu never covers.
  Rect get faceRect => Rect.fromLTWH(
    tileRect.left,
    tileRect.top,
    tileRect.width,
    HomeTileMetrics.iconBox + HomeTileMetrics.labelGap + HomeTileMetrics.label,
  );

  HomeAppMenu copyWith({
    List<AppMenuOption>? options,
    DesktopAppDetails? details,
    bool? armed,
    HomeAppMenuPhase? phase,
  }) => HomeAppMenu(
    item: item,
    index: index,
    inFolder: inFolder,
    tileRect: tileRect,
    options: options ?? this.options,
    details: details ?? this.details,
    armed: armed ?? this.armed,
    phase: phase ?? this.phase,
  );
}

/// The long-press menu of an app on home. A hold lifts the app and opens
/// its menu while the finger is still down; moving past
/// [AppMenuStyle.dragSlop] hands the icon to a drag and closes the menu.
/// Released without moving, the menu stays: a tap on the lifted icon opens
/// the app, a drag from it moves the app, a tap outside closes the menu.
class HomeAppMenuController {
  HomeAppMenuController(this._host);

  final HomeAppMenuHost _host;

  /// A lifted icon grows by this much, as a dragged one does.
  static const double liftScale = 1.12;

  final menu = ValueNotifier<HomeAppMenu?>(null);

  /// Home dims behind the held app.
  final dimmed = ValueNotifier(false);

  /// Apps leaving home from their menu, kept off the grid until the catalog
  /// has caught up.
  final leaving = ValueNotifier<Set<String>>(const {});
  final undo = ValueNotifier<AppUndo?>(null);

  ShellPopupHandle? _popup;

  /// Where the holding finger went down, while it is down.
  Offset? _hold;

  /// Where it went down, for a later drag from the lifted icon.
  Offset _anchor = Offset.zero;

  /// A press on the lifted icon of an open menu, and whether it drags.
  Offset? _iconPress;
  bool _iconDrag = false;

  /// The menu's layer has finished leaving.
  bool _gone = false;

  bool get open => menu.value != null;

  void hold(
    HomeGridItem item,
    int index,
    Rect tileRect,
    Offset pointer, {
    required bool inFolder,
  }) {
    _dismiss();
    final ref = _host.ref;
    ref.read(hapticsServiceProvider).heavyClick();
    _host.drag.hold(
      item: item,
      source: index,
      inFolder: inFolder,
      tileRect: tileRect,
      global: pointer,
    );
    _hold = pointer;
    _anchor = pointer;
    _gone = false;
    final shown = HomeAppMenu(
      item: item,
      index: index,
      inFolder: inFolder,
      tileRect: tileRect,
    );
    menu.value = shown;
    dimmed.value = true;
    _popup = ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          keyName: 'home-app-menu',
          debugLabel: 'Home app menu',
          pointerPolicy: ShellPointerPolicy.fullScene,
          keyboardPolicy: ShellKeyboardPolicy.capture,
          dismissPolicy: ShellDismissPolicy.none,
          // The layer animates itself, from the icon.
          transitionDuration: Duration.zero,
          barrierColor: const Color(0x00000000),
          builder: (_, _) => HomeAppMenuLayer(controller: this),
        );
    unawaited(_readOptions(shown));
  }

  Future<void> _readOptions(HomeAppMenu shown) async {
    final app = shown.item.app;
    final details = await loadAppMenuDetails(_host.ref, app);
    final current = menu.value;
    if (current == null ||
        current.item.id != shown.item.id ||
        current.phase != HomeAppMenuPhase.open) {
      return;
    }
    menu.value = current.copyWith(
      details: details,
      options: appMenuOptions(
        app: app,
        details: details,
        inFolder: shown.inFolder,
      ),
    );
  }

  // The holding finger ---------------------------------------------------------

  /// The holding finger moved to [global]. True while the menu keeps it:
  /// within the slop the icon follows on a rubber band; past it the drag
  /// takes over and home moves it.
  bool move(Offset global) {
    final start = _hold;
    if (start == null) return false;
    final pull = global - start;
    if (pull.distance < AppMenuStyle.dragSlop) {
      _host.drag.follow(start + rubberBandOffset(pull, AppMenuStyle.dragSlop));
      return true;
    }
    _hold = null;
    _handOff(global);
    return false;
  }

  /// The holding finger lifted: the icon springs back and the menu stays.
  /// A cancelled press closes the menu.
  void up({bool cancelled = false}) {
    final start = _hold;
    if (start == null) return;
    _hold = null;
    if (cancelled) {
      close();
    } else {
      _host.drag.follow(start, settle: true);
    }
  }

  void _handOff(Offset global) {
    final current = menu.value;
    if (current == null || current.phase != HomeAppMenuPhase.open) return;
    _host.drag.engage(global);
    dimmed.value = false;
    menu.value = current.copyWith(phase: HomeAppMenuPhase.handOff);
  }

  // The menu's layer -------------------------------------------------------------

  /// A press on the lifted icon while the menu shows.
  void iconDown(Offset global) {
    if (menu.value?.phase != HomeAppMenuPhase.open || _hold != null) return;
    _iconPress = global;
    _iconDrag = false;
  }

  /// The icon moves with the press from where the hold left it.
  void iconMove(Offset global) {
    final press = _iconPress;
    if (press == null) return;
    final moved = _anchor + (global - press);
    if (!_iconDrag) {
      if ((global - press).distance <= AppMenuStyle.touchSlop) return;
      // The icon drags at once: no second hold.
      _iconDrag = true;
      _handOff(moved);
    }
    _host.drag.move(moved);
  }

  void iconUp(Offset global, {bool cancelled = false}) {
    final press = _iconPress;
    _iconPress = null;
    if (press == null) return;
    if (_iconDrag) {
      _iconDrag = false;
      _host.drag
        ..move(_anchor + (global - press))
        ..end(cancelled: cancelled);
      if (_gone) _finish();
    } else if (!cancelled) {
      _openApp();
    }
  }

  /// A press outside the icon and the menu.
  void outside() => close();

  /// The layer has finished leaving; the popup goes once no press on it is
  /// left.
  void gone() {
    _gone = true;
    if (_iconPress == null) _finish();
  }

  void _finish() {
    _popup?.close();
    _popup = null;
    if (menu.value?.phase != HomeAppMenuPhase.open) menu.value = null;
  }

  // Closing ------------------------------------------------------------------

  /// Shrinks the menu into the icon, which settles back into its tile.
  void close() {
    final current = menu.value;
    if (current == null || current.phase != HomeAppMenuPhase.open) return;
    _hold = null;
    dimmed.value = false;
    menu.value = current.copyWith(phase: HomeAppMenuPhase.closing);
    if (_host.drag.held) _host.drag.end(cancelled: true);
  }

  /// Home went away: everything goes at once.
  void cancel() {
    _hold = null;
    _iconPress = null;
    _dismiss();
  }

  void _dismiss() {
    _popup?.close();
    _popup = null;
    menu.value = null;
    dimmed.value = false;
  }

  void dispose() {
    _dismiss();
    menu.dispose();
    dimmed.dispose();
    leaving.dispose();
    undo.dispose();
  }

  // Options --------------------------------------------------------------------

  void _openApp() {
    final current = menu.value;
    if (current == null) return;
    close();
    _host.launch(current.item, current.liftedRect);
  }

  void choose(AppMenuOption option) {
    final current = menu.value;
    if (current == null || current.phase != HomeAppMenuPhase.open) return;
    final ref = _host.ref;
    switch (option.kind) {
      case AppMenuOptionKind.shortcut:
        close();
        unawaited(
          launchHomeApp(
            _host.context,
            ref,
            current.item,
            current.liftedRect,
            action: option.action,
          ),
        );
      case AppMenuOptionKind.info:
        close();
        openAppInfo(ref, current.details);
      case AppMenuOptionKind.store || AppMenuOptionKind.website:
        close();
        openStorePage(ref, current.details);
      case AppMenuOptionKind.removeFromFolder:
        // The folder closes, and the held app lands on this page.
        _host.folders.close();
        close();
      case AppMenuOptionKind.hide:
        unawaited(_hide(current));
      case AppMenuOptionKind.uninstall when !current.armed:
        ref.read(hapticsServiceProvider).pulse();
        menu.value = current.copyWith(armed: true);
      case AppMenuOptionKind.uninstall:
        unawaited(_uninstall(current));
    }
  }

  String _nameOf(HomeAppMenu shown) =>
      shown.item.app?.name ??
      shown.item.localApp?.titleFor(_host.context) ??
      '';

  /// The app shrinks away and stays off the grid.
  void _leave(HomeAppMenu shown) {
    _hold = null;
    dimmed.value = false;
    menu.value = shown.copyWith(phase: HomeAppMenuPhase.closing);
    _host.drag.vanish();
    leaving.value = {...leaving.value, shown.item.id};
  }

  void _stay(String id) => leaving.value = {...leaving.value}..remove(id);

  Future<void> _hide(HomeAppMenu shown) async {
    final app = shown.item.app;
    if (app == null) return;
    final l10n = _host.context.l10n;
    final name = _nameOf(shown);
    final place = _placeOf(shown);
    _leave(shown);
    final hiding = await hideApp(_host.ref, app);
    if (hiding == null) {
      _stay(shown.item.id);
      undo.value = AppUndo(l10n.homeAppMenuHideFailed(name));
      return;
    }
    undo.value = AppUndo(
      l10n.homeAppMenuHidden(name),
      onUndo: () => unawaited(_showAgain(shown.item.id, hiding, place)),
    );
    await _await(shown.item.id, present: false);
    _stay(shown.item.id);
  }

  Future<void> _showAgain(
    String id,
    DesktopAppHiding hiding,
    _HomePlace place,
  ) async {
    leaving.value = {...leaving.value, id};
    await showAppAgain(_host.ref, hiding);
    await _await(id, present: true);
    _restore(id, place);
    _stay(id);
  }

  Future<void> _uninstall(HomeAppMenu shown) async {
    final installer = shown.details.installer;
    if (installer == null) return;
    final l10n = _host.context.l10n;
    final name = _nameOf(shown);
    _leave(shown);
    undo.value = AppUndo(l10n.homeAppMenuUninstalling(name));
    final failure = await uninstallApp(_host.ref, installer);
    if (failure != null) {
      debugPrint('App menu: uninstalling $name failed: $failure');
      _stay(shown.item.id);
      undo.value = AppUndo(l10n.homeAppMenuUninstallFailed(name));
      return;
    }
    undo.value = AppUndo(l10n.homeAppMenuUninstalled(name));
    await _await(shown.item.id, present: false);
    _stay(shown.item.id);
  }

  // Home's layout ------------------------------------------------------------

  bool _onHome(String id) =>
      _host.grid?.apps.any((app) => app.id == id) ?? false;

  /// Completes once the app with [id] is on home, or off it; or after a
  /// while, should the catalog not change.
  Future<void> _await(String id, {required bool present}) async {
    if (_onHome(id) == present) return;
    final done = Completer<void>();
    final subscription = _host.ref.listenManual(homeGridControllerProvider, (
      _,
      _,
    ) {
      if (_onHome(id) == present && !done.isCompleted) done.complete();
    });
    try {
      await done.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      // The watcher or the next rescan brings the change later.
    } finally {
      subscription.close();
    }
  }

  _HomePlace _placeOf(HomeAppMenu shown) {
    final folder = shown.inFolder ? _host.grid?.slots[shown.index] : null;
    return (
      index: shown.index,
      folderId: folder?.id,
      folderName: folder?.folderName,
    );
  }

  /// Puts an app that came back where it was: its cell, when still free,
  /// or its folder.
  void _restore(String id, _HomePlace place) {
    final grid = _host.grid;
    final geometry = _host.geometry;
    if (grid == null || geometry == null) return;
    final at = grid.slots.indexWhere((slot) => slot?.id == id);
    if (at < 0) return;
    final controller = _host.gridController;
    final folderId = place.folderId;
    if (folderId == null) {
      if (at != place.index &&
          place.index < grid.slots.length &&
          HomeGridLayout.anchorForCell(place.index, grid.slots) == null &&
          controller.canMoveSlot(at, place.index, geometry.pageSize)) {
        controller.moveSlot(at, place.index, geometry.pageSize);
      }
      return;
    }
    var folder = grid.slots.indexWhere((slot) => slot?.id == folderId);
    // A folder left with one app became that app, where the folder was.
    if (folder < 0 && grid.slots[place.index]?.isApp == true) {
      folder = place.index;
    }
    if (folder >= 0 && controller.canMerge(at, folder)) {
      controller.merge(at, folder, folderName: place.folderName ?? '');
    }
  }
}

typedef _HomePlace = ({int index, String? folderId, String? folderName});

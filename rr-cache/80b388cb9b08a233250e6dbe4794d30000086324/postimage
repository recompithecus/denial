import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show VelocityTracker, kTouchSlop;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, PipelineOwner, RenderProxyBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/launcher.dart' show LauncherSourceHit;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/rendering.dart'
    show
        CompositedTranslation,
        WindowBackdropCache,
        WindowBackdropMotion,
        WindowBackdropSlice;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import '../../features/default_shell/panel_composition.dart'
    show launcherSourcesProvider;
import '../../features/mobile/mobile_wallpaper_client.dart'
    show homeWallpaperClientProvider;
import '../../state/osk_shape.dart';
import '../../state/osk_strip_halves.dart';
import '../../state/osk_app_scale.dart';
import '../../state/reference_shell_controller.dart';
import '../../state/reference_shell_metrics.dart';
import '../../state/status_bar_height.dart';
import '../../widgets/back_gesture_layer.dart';
import '../../widgets/edge_panel_layer.dart' show KeyboardRide;
import '../../widgets/mobile_ui_metrics.dart';
import '../home_drawer_reflow.dart';
import '../home_drawer_search.dart';
import '../home_grid_geometry.dart' show homeIconSizeProvider;
import '../photos/home_drawer_photo_search.dart';
import '../photos/home_drawer_photo_slivers.dart';
import '../photos/home_drawer_photo_tiles.dart';
import 'home_app_tile.dart' show HomeTileGround;
import 'home_drawer_metrics.dart';
import 'home_drawer_parts.dart';
import 'home_drawer_recent.dart';
import 'home_drawer_results.dart';
import 'home_drawer_search_bar.dart';
import 'sheet_pull_physics.dart';

/// Every app, by name: those on home, folders opened, and those taken off
/// it, in a full-screen glass sheet that rises from the bottom as
/// [openness] goes from 0 to 1. Pulled down from the top of its list, it
/// follows the finger up and down until the finger lifts, and [onDrag] and
/// [onDragEnd] report it. A hold on an app hands it to [onHold].
///
/// A search field at the bottom narrows the apps, and rides on the keyboard
/// it opens. The keyboard then belongs to the sheet: pulled down, the sheet
/// takes the field and the keyboard with it as one piece, and pushed back up
/// it brings them back.
///
/// What a search finds grows up from the field, by the thumb: the best match
/// next to it, on a pill of the accent. A search also finds the apps the user
/// hid, after all others. Without one, a Recent row above the list shows the
/// apps opened last.
///
/// Simon's choices, 20 Dec 2026 (app-drawer-design-mock, DIRECTION.md);
/// the keyboard on opening and the names under icons are his settings in
/// the home editor (layout.json `keyboardOnOpen`, `showLabels`).
class HomeAppDrawer extends ConsumerStatefulWidget {
  const HomeAppDrawer({
    super.key,
    required this.openness,
    required this.slots,
    required this.offHome,
    required this.columns,
    required this.onLaunch,
    required this.onHold,
    required this.onDrag,
    required this.onDragEnd,
  });

  final Animation<double> openness;
  final List<HomeGridItem?> slots;

  /// The apps taken off home.
  final List<HomeGridItem> offHome;
  final int columns;

  /// Opens an app from its icon, in global coordinates.
  final void Function(HomeGridItem app, Rect iconRect) onLaunch;

  /// The finger held [app], whose tile is at [tileRect], at [global]; from
  /// now on it carries the app, and the drawer no longer follows it.
  final void Function(HomeGridItem app, Rect tileRect, Offset global) onHold;

  /// Downward travel, in logical pixels.
  final ValueChanged<double> onDrag;

  /// The release's downward velocity, in logical pixels per second.
  final ValueChanged<double> onDragEnd;

  @override
  ConsumerState<HomeAppDrawer> createState() => _HomeAppDrawerState();
}

class _HomeAppDrawerState extends ConsumerState<HomeAppDrawer>
    with SingleTickerProviderStateMixin, HomeDrawerPhotoSearch<HomeAppDrawer> {
  final _scroll = ScrollController();

  /// The box the drawer's layers are laid out in: a preview grows in it.
  final _stack = GlobalKey(debugLabel: 'app drawer stack');

  @override
  HomeDrawerSearch get drawerSearch => _search;

  @override
  ScrollController get drawerScroll => _scroll;

  @override
  GlobalKey get drawerStackKey => _stack;

  @override
  void hideDrawerKeyboard() => _blankTapped();

  @override
  void closeDrawer() => _close();

  final _translation = ValueNotifier(Offset.zero);
  double _height = 0;
  late bool _offstage;

  /// Fully open: the moment the keyboard may come with the drawer.
  bool _open = false;

  /// The finger that moves the list, or the sheet once it pulls.
  int? _pointer;

  /// The list was at its top and the finger moved down: the finger holds
  /// the sheet, and the list stays still, until it lifts.
  bool _pulling = false;
  late VelocityTracker _velocity;

  late final _physics = SheetPullPhysics(pulling: () => _pulling);

  List<HomeGridItem?>? _sortedSlots;
  List<HomeGridItem>? _sortedOffHome;
  Locale? _sortedLocale;
  List<DrawerApp> _sortedApps = const [];
  List<HomeGridItem>? _describedHidden;
  Locale? _hiddenLocale;
  List<DrawerApp> _hiddenApps = const [];

  late final ReferenceShellController _shell = ref.read(
    referenceShellProvider.notifier,
  );

  /// The search field and what it finds.
  final _search = HomeDrawerSearch();

  /// The search the list shows, and the apps in it.
  String _query = '';
  List<HomeGridItem> _shown = const [];

  /// With the photo service, a search shows one row of apps: the best
  /// first, and when more are found than fit, the row's last place is
  /// "+N", which shows them all, as without the service.
  bool _appsExpanded = false;

  late final MotionController _reflowProgress;
  late final DrawerReflow<HomeGridItem> _reflow;

  /// The app grid in the list, and its layout of the last build.
  final _grid = GlobalKey(debugLabel: 'app drawer grid');
  Size _size = Size.zero;
  double _edge = 0;
  int _columns = 4;
  double _tileHeight = 0;

  /// What stands before the grid while nothing is searched.
  double _browseLead = 0;

  /// The room the field keeps under what a search finds, but for the
  /// keyboard, and how far above the keyboard the field stands.
  double _barClearance = 0;
  double _barRoom = 0;
  double _barKeyboardGap = 0;

  /// The keyboard is up for the search: the sheet takes it down along.
  bool _holdsKeyboard = false;

  /// The finger came down on the search field, and where.
  Offset? _barDown;

  @override
  void initState() {
    super.initState();
    _reflowProgress = MotionController(
      vsync: this,
      value: 1,
      duration: Motion.scaled(const Duration(milliseconds: 300)),
    )..addStatusListener(_reflowStatusChanged);
    _reflow = DrawerReflow(progress: _reflowProgress, idOf: (app) => app.id);
    _search.addListener(_searchChanged);
    _search.focus.addListener(_searchFocusChanged);
    _offstage = widget.openness.value == 0;
    _open = widget.openness.value >= 1;
    widget.openness.addListener(_syncOpenness);
    _syncTranslation();
    initPhotoSearch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _search.sources = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(launcherSourcesProvider);
  }

  @override
  void didUpdateWidget(covariant HomeAppDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openness != widget.openness) {
      oldWidget.openness.removeListener(_syncOpenness);
      widget.openness.addListener(_syncOpenness);
      _offstage = widget.openness.value == 0;
      _syncTranslation();
    }
  }

  void _syncTranslation() {
    final offset = (1 - widget.openness.value) * _height;
    _translation.value = Offset(0, offset);
    if (!_holdsKeyboard) return;
    if (!_search.focus.hasFocus && _shell.edgePanelExtent.value == 0) {
      // It closed on its own.
      _holdsKeyboard = false;
      _shell.sinkEdgePanel(0);
    } else {
      _shell.sinkEdgePanel(offset);
    }
  }

  void _syncOpenness() {
    _syncTranslation();
    final value = widget.openness.value;
    final offstage = value == 0;
    if (offstage != _offstage && mounted) {
      setState(() => _offstage = offstage);
      if (offstage) _endSearch();
      // Opening, it reads the hidden apps again: one hidden or shown since.
      if (!offstage) ref.invalidate(homeDrawerHiddenAppsProvider);
    }
    final open = value >= 1;
    if (open != _open) {
      _open = open;
      if (open) _keyboardOnOpen();
    }
  }

  /// With the user's Drawer keyboard on, the field takes focus and
  /// the keyboard comes up once the drawer stands open.
  void _keyboardOnOpen() {
    final options = ref.read(homeGridControllerProvider).asData?.value;
    if (options == null || !options.keyboardOnOpen) return;
    _search.focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_search.focus.hasFocus) return;
      _search.focus.context
          ?.findAncestorStateOfType<EditableTextState>()
          ?.requestKeyboard();
    });
  }

  // Search -------------------------------------------------------------------

  void _searchFocusChanged() {
    final focused = _search.focus.hasFocus;
    _shell.setKeyboardFieldRides(focused);
    if (focused) {
      _holdsKeyboard = true;
      _syncTranslation();
    }
  }

  /// Results show: words typed, or photos like one.
  bool get _searching => _query.isNotEmpty || likeThis != null;

  /// The apps the list has room for; More like this finds photos only.
  List<HomeGridItem> _appsShown() {
    if (likeThis != null) return const [];
    final apps = _search.apps;
    if (!photosOn || !_search.active || _appsExpanded) return apps;
    return apps.length > _columns ? apps.sublist(0, _columns - 1) : apps;
  }

  void _searchChanged() {
    final query = _search.query;
    if (query == _query) {
      // The launcher sources answered.
      setState(() {});
      return;
    }
    final from = _shown;
    final was = _gridNow();
    final scroll = _scroll.hasClients ? _scroll.offset : 0.0;
    if (!_searching && was != null) _browseLead = was.padding.top;
    photoQueryChanged();
    setState(() {
      _query = query;
      _appsExpanded = false;
    });
    if (was == null || _offstage) return;
    _reflow.start(
      from: from,
      to: _appsShown(),
      was: was,
      metrics: _gridWith(
        _searching ? _footRoom(_shell.edgePanelExtent.value) : _browseLead,
      ),
      scroll: scroll,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _reflow.settle();
    } else {
      unawaited(_reflowProgress.forward(from: 0));
    }
    // The best answers are at the top.
    if (scroll != 0) _scroll.jumpTo(0);
  }

  void _reflowStatusChanged(AnimationStatus status) {
    if (status.isCompleted) setState(_reflow.settle);
  }

  /// The grid's places with [lead] before it in the list.
  DrawerGridMetrics _gridWith(double lead) {
    final metrics = HomeDrawerMetrics.of(context);
    return DrawerGridMetrics(
      viewport: _size,
      padding: EdgeInsets.fromLTRB(
        _edge,
        _searching ? 0 : lead,
        _edge,
        _searching ? lead : 0,
      ),
      columns: _columns,
      tileHeight: _tileHeight,
      columnGap: metrics.columnGap,
      rowGap: metrics.rowGap,
      rightToLeft: Directionality.of(context) == TextDirection.rtl,
      fromBottom: _searching,
    );
  }

  /// The grid's places as the list shows it.
  DrawerGridMetrics? _gridNow() {
    final grid = _grid.currentContext?.findRenderObject();
    if (grid is! RenderSliver || grid.geometry == null) return null;
    return _gridWith(grid.constraints.precedingScrollExtent);
  }

  /// The room under what a search finds with the keyboard standing [extent]
  /// above the screen's bottom: the field's, wherever it rides.
  double _footRoom(double extent) =>
      math.max(_barClearance, extent + _barKeyboardGap) + _barRoom;

  /// The search key opens the first thing found: an app, or else what a
  /// plugin found, or else the best photo that clearly fits (never a closest
  /// one).
  void _openFirst() {
    if (!_searching) return;
    final first = _appsShown().firstOrNull;
    if (first == null) {
      if (likeThis == null && _search.hits.isNotEmpty) {
        _activate(_search.hits.first);
      } else {
        openEnterPhoto(photoSection(context, appsFound: false, columns: 0));
      }
      return;
    }
    final grid = _gridNow();
    final box = context.findRenderObject();
    if (grid == null || box is! RenderBox || !box.hasSize) return;
    final tile = grid
        .tileAt(0, scroll: _scroll.hasClients ? _scroll.offset : 0)
        .shift(box.localToGlobal(_translation.value));
    _launch(
      first,
      HomeDrawerMetrics.of(context)
          .iconRectIn(tile, ref.read(homeIconSizeProvider)),
    );
  }

  void _activate(LauncherSourceHit hit) {
    _endSearch(slides: true);
    _close();
    hit.result.onActivate();
  }

  /// The drawer is gone, or an app leaves it: the next time it opens it
  /// shows every app. The keyboard has left with the sheet that took it down;
  /// one still up where the sheet vanishes at once [slides] away by itself.
  void _endSearch({bool slides = false}) {
    _holdsKeyboard = false;
    final focused = _search.focus.hasFocus;
    // The sheet may have been put away while the tree is being built, when
    // the shell's state cannot change.
    scheduleMicrotask(() {
      if (!mounted) return;
      if (slides) _shell.sinkEdgePanel(0);
      if (focused && _search.focus.hasFocus) {
        _shell.dismissEdgePanel();
        _search.focus.unfocus();
      }
      if (_shell.edgePanelExtent.value == 0) _shell.sinkEdgePanel(0);
      endPhotoSearch();
      _search.reset();
      _reflowProgress.value = 1;
    });
  }

  void _launch(HomeGridItem app, Rect iconRect) {
    _endSearch(slides: true);
    widget.onLaunch(app, iconRect);
  }

  /// A tap between the apps puts the keyboard away, as anywhere outside a
  /// field.
  void _blankTapped() {
    if (_search.focus.hasFocus) _shell.dismissEdgePanel();
    _search.focus.unfocus();
  }

  /// Back closes a photo's preview, then the keyboard, then More like this
  /// (back to the preview it came from), then empties the search, then
  /// closes the drawer.
  void _back() {
    if (preview != null) {
      photoBack();
    } else if (_search.focus.hasFocus &&
        ref.read(referenceShellProvider).edgePanelVisible) {
      _blankTapped();
    } else if (photoBack()) {
      // Left More like this.
    } else if (_search.active) {
      _search.clear();
    } else {
      _close();
    }
  }

  /// Closes the drawer as a downward fling does.
  void _close() => widget.onDragEnd(_closingFling);
  static const double _closingFling = 10000;

  List<DrawerApp> _appsFor(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    if (identical(_sortedSlots, widget.slots) &&
        identical(_sortedOffHome, widget.offHome) &&
        _sortedLocale == locale) {
      return _sortedApps;
    }
    _sortedSlots = widget.slots;
    _sortedOffHome = widget.offHome;
    _sortedLocale = locale;
    _sortedApps = [
      for (final app in {
        ...HomeGridLayout.appsIn(widget.slots),
        ...widget.offHome,
      })
        DrawerApp.of(context, app),
    ]..sort((a, b) => a.name.compareTo(b.name));
    return _sortedApps;
  }

  /// The apps the user hid, as a search reads them.
  List<DrawerApp> _hiddenFor(BuildContext context) {
    final hidden = ref.watch(homeDrawerHiddenAppsProvider).asData?.value;
    final locale = Localizations.maybeLocaleOf(context);
    if (identical(hidden, _describedHidden) && _hiddenLocale == locale) {
      return _hiddenApps;
    }
    _describedHidden = hidden;
    _hiddenLocale = locale;
    return _hiddenApps = [
      for (final app in hidden ?? const <HomeGridItem>[])
        DrawerApp.of(context, app),
    ];
  }

  @override
  void dispose() {
    widget.openness.removeListener(_syncOpenness);
    if (_holdsKeyboard || _search.focus.hasFocus) {
      final shell = _shell;
      scheduleMicrotask(() {
        shell
          ..setKeyboardFieldRides(false)
          ..sinkEdgePanel(0);
      });
    }
    _search.focus.removeListener(_searchFocusChanged);
    _reflowProgress.dispose();
    disposePhotoSearch();
    _search.dispose();
    _translation.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  /// The list shows its top: a finger moving down there pulls the sheet. A
  /// search's list runs from the bottom, so its top is its far end.
  bool get _atTop {
    if (!_scroll.hasClients) return false;
    final position = _scroll.position;
    return _searching
        ? position.pixels >= position.maxScrollExtent
        : position.pixels <= position.minScrollExtent;
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    // A preview takes its own pull: it closes, not the drawer.
    if (preview != null) return;
    _velocity.addPosition(event.timeStamp, event.position);
    if (!_pulling && event.delta.dy > 0) {
      final barDown = _barDown;
      _pulling = barDown != null
          // The field moves the sheet wherever the list is, once the finger
          // cannot be a tap on it.
          ? event.position.dy - barDown.dy > kTouchSlop
          : _atTop;
    }
    if (_pulling) widget.onDrag(event.delta.dy);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _barDown = null;
    if (!_pulling) return;
    _pulling = false;
    widget.onDragEnd(
      event is PointerUpEvent ? _velocity.getVelocity().pixelsPerSecond.dy : 0,
    );
  }

  void _hold(HomeGridItem app, Rect tileRect, Offset global) {
    // The finger carries the app now, neither the list nor the sheet.
    _pointer = null;
    _pulling = false;
    // The app lands on home, clear of the keyboard.
    _endSearch(slides: true);
    widget.onHold(app, tileRect, global);
  }

  // Layout -------------------------------------------------------------------

  /// The gaps and whether names show, for a drawer [size] with the keyboard
  /// standing [keyboardHeight]. Space yields first: when one row of named
  /// icons does not fit between the status bar and the field above the
  /// keyboard (a turned phone), the gaps around the list and the field go;
  /// when even then it does not fit, the names go. Nothing else is taken away.
  HomeDrawerSpaces _spacesFor(
    HomeDrawerMetrics metrics,
    Size size,
    double keyboardHeight,
    bool labels,
    double belowStatusBar,
  ) {
    final roomy = HomeDrawerSpaces(
      top: metrics.top,
      aboveField: metrics.aboveField,
      aboveKeyboard: metrics.aboveKeyboard,
      labels: labels,
    );
    if (keyboardHeight == 0) return roomy;
    final room =
        size.height - belowStatusBar - metrics.fieldHeight - keyboardHeight;
    if (room - roomy.gaps >= metrics.tileHeight(labels: labels)) return roomy;
    final tight = HomeDrawerSpaces(
      top: 0,
      aboveField: 0,
      aboveKeyboard: 0,
      labels: labels,
    );
    if (room >= metrics.tileHeight(labels: labels)) return tight;
    return tight.withoutLabels();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final metrics = HomeDrawerMetrics.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final belowStatusBar = padding.top + statusBarHeightOf(context, ref);
    final hasLiveWallpaper = ref.watch(homeWallpaperClientProvider) != null;
    final cachedBackdrop =
        theme.effectivePanelOpacity < 1.0 && !hasLiveWallpaper
        ? WindowBackdropCache.maybeOf(context)
        : null;
    _search.index(_appsFor(context), hidden: _hiddenFor(context));
    final found = likeThis == null ? _search.apps : const <HomeGridItem>[];
    final showLabels = ref.watch(
      homeGridControllerProvider.select(
        (value) => value.asData?.value.showLabels ?? true,
      ),
    );
    final keyboardUp =
        ref.watch(
          referenceShellProvider.select(
            (state) => state.keyboardFieldRides && state.edgePanelVisible,
          ),
        ) &&
        !_offstage;
    final keyboardHeight = keyboardUp
        ? ReferenceShellMetrics.edgePanelHeight(
            MediaQuery.sizeOf(context),
            shortcuts: ref.watch(
              referenceShellProvider.select((state) => state.oskShortcuts),
            ),
            shape: ref.watch(oskShapeProvider),
            stripOverHalves: ref.watch(oskStripOverHalvesProvider),
            appScale: ref.watch(oskAppScaleProvider),
          )
        : 0.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final spaces = _spacesFor(
          metrics,
          constraints.biggest,
          keyboardHeight,
          showLabels,
          belowStatusBar,
        );
        _size = constraints.biggest;
        _edge = metrics.edgeFor(constraints.maxWidth);
        _columns = metrics.columnsFor(
          constraints.maxWidth - 2 * _edge,
          widget.columns,
        );
        _tileHeight = metrics.tileHeight(labels: spaces.labels);
        _barClearance = padding.bottom + metrics.pillArea;
        _barKeyboardGap = spaces.aboveKeyboard;
        _barRoom = metrics.fieldHeight + spaces.aboveField + spaces.top;
        final apps = _shown = _appsShown();
        final overlay = photoPreviewLayer();
        if (_height != height) {
          _height = height;
          _syncTranslation();
        }
        final foreground = TextFieldTapRegion(
          // The apps and the sheet belong to the search: a touch on
          // them keeps the keyboard, which the sheet may take along.
          child: Listener(
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              key: _stack,
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onTap: _blankTapped,
                  child: _list(
                    apps,
                    found.length - apps.length,
                    metrics,
                    spaces,
                    keyboardHeight,
                    belowStatusBar: belowStatusBar,
                    paintBackdrop: cachedBackdrop == null,
                  ),
                ),
                if (_reflow.leaving.isNotEmpty) _leavingTiles(spaces.labels),
                _searchBar(),
                if (overlay != null) Positioned.fill(child: overlay),
                MobileBackGestureLayer(onBack: _back),
              ],
            ),
          ),
        );
        // No fade: glass under an opacity layer has nothing to blur.
        // Closed, it paints nothing, yet a finger that pulled it down
        // holds it. Snap vertical offset to physical pixels so placed
        // GPU blits stay 1:1 exact without bilinear softening or settle
        // re-rasterization.
        return Offstage(
          offstage: _offstage,
          child: CompositedTranslation(
            translation: _translation,
            devicePixelRatio: dpr,
            child: WindowBackdropMotion(
              motion: _translation,
              child: Semantics(
                container: true,
                label: context.l10n.homeDrawerSemantics,
                child: cachedBackdrop != null
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          // Reuse home's pre-frosted static wallpaper with the
                          // sheet's darkness folded into the single glass pass
                          // instead of running a full-screen live blur on every
                          // frame of the drawer slide.
                          Positioned.fill(
                            child: Builder(
                              builder: (context) {
                                final moving =
                                    WindowBackdropCache.maybeOf(context) ??
                                    cachedBackdrop;
                                return WindowBackdropCache(
                                  backdrop: moving.backdrop,
                                  motion: moving.motion,
                                  frame: moving.frame,
                                  overlayColor: ShellMediaColors.darkness
                                      .withValues(
                                        alpha: MobileUiMetrics.sheetDarkness,
                                      ),
                                  child: Builder(
                                    builder: (context) => WindowBackdropSlice(
                                      cache:
                                          WindowBackdropCache.maybeOf(
                                            context,
                                          ) ??
                                          moving,
                                      glass: theme.windowGlassShading,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          foreground,
                        ],
                      )
                    : ShellBackdropBlur(
                        separateChild: true,
                        blur: theme.effectivePanelOpacity < 1.0,
                        borderRadius: BorderRadius.zero,
                        // Paint the dark backing inside the scroll viewport via
                        // DecoratedSliver so the entire drawer foreground (backing +
                        // icons + labels) lands in RenderViewport's single full-screen
                        // PictureLayer. The engine then automatically isolates it from
                        // the status bar and places it on the GPU once for the whole
                        // slide.
                        child: foreground,
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  SliverGridDelegate _gridDelegate(
    HomeDrawerMetrics metrics, {
    required double rowGap,
    required bool labels,
  }) => SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: _columns,
    mainAxisExtent: metrics.tileHeight(labels: labels),
    mainAxisSpacing: rowGap,
    crossAxisSpacing: metrics.columnGap,
  );

  /// Every app from the top, under the Recent row, or what a search finds
  /// from the bottom up, the best match next to the field. [moreApps] are
  /// found beyond [apps].
  Widget _list(
    List<HomeGridItem> apps,
    int moreApps,
    HomeDrawerMetrics metrics,
    HomeDrawerSpaces spaces,
    double keyboardHeight, {
    required double belowStatusBar,
    required bool paintBackdrop,
  }) {
    final sides = EdgeInsets.symmetric(horizontal: _edge);
    final underStatusBar = SliverToBoxAdapter(
      child: SizedBox(height: belowStatusBar + spaces.top),
    );
    final section = _searching
        ? photoSection(
            context,
            appsFound: apps.isNotEmpty,
            columns: HomeDrawerPhotoMetrics.of(context)
                .columnsFor(_size.width - 2 * _edge),
          )
        : const PhotoSection();
    final group = SliverMainAxisGroup(
      slivers: [
        if (_searching)
          // What is found stays next to the field as it rides.
          SliverToBoxAdapter(
            child: ValueListenableBuilder<double>(
              valueListenable: _shell.edgePanelExtent,
              builder: (context, extent, _) =>
                  SizedBox(height: _footRoom(extent)),
            ),
          )
        else ...[
          underStatusBar,
          ..._recentSlivers(apps, metrics, spaces),
        ],
        SliverPadding(
          padding: sides,
          sliver: SliverGrid(
            key: _grid,
            gridDelegate: _gridDelegate(
              metrics,
              rowGap: metrics.rowGap,
              labels: spaces.labels,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => index == apps.length
                  // The row's last place, when more apps are found than it
                  // holds.
                  ? HomeDrawerMoreTile(
                      count: moreApps,
                      label: context.l10n.homeDrawerMoreApps(moreApps),
                      size: metrics.icon,
                      onTap: () => setState(() => _appsExpanded = true),
                    )
                  : _appTile(
                      apps[index],
                      first: index == 0,
                      labels: spaces.labels,
                    ),
              childCount: apps.length + (moreApps > 0 ? 1 : 0),
              addRepaintBoundaries: false,
              // An app that moves in the list keeps its tile and icon.
              findChildIndexCallback: (key) {
                final id = (key as ValueKey<String>).value;
                final index = apps.indexWhere((app) => app.id == id);
                return index < 0 ? null : index;
              },
            ),
          ),
        ),
        if (_searching) ...[
          ..._hitSlivers(apps, metrics, photosFound: !section.isEmpty),
          ..._photoSlivers(
            section,
            apps,
            metrics,
            spaces,
            keyboardHeight,
            belowStatusBar,
          ),
          underStatusBar,
        ] else
          // The last row scrolls clear of the field, wherever it stands.
          SliverToBoxAdapter(
            child: SizedBox(height: _footRoom(keyboardHeight)),
          ),
        const SliverFillRemaining(
          hasScrollBody: false,
          child: SizedBox.shrink(),
        ),
      ],
    );
    final backing = MobileUiMetrics.sheetBacking(ShellTheme.of(context));
    final list = CustomScrollView(
      controller: _scroll,
      physics: _physics,
      reverse: _searching,
      slivers: [
        if (paintBackdrop)
          DecoratedSliver(
            decoration: BoxDecoration(
              // Dark like the wallpaper under home: the labels are white. With
              // nothing blurred behind it, it hides home instead.
              color: backing,
            ),
            sliver: group,
          )
        else
          group,
      ],
    );
    return backing.a < 1 ? list : HomeTileGround(color: backing, child: list);
  }

  Widget _appTile(
    HomeGridItem app, {
    required bool first,
    required bool labels,
  }) {
    final tile = HomeDrawerAppTile(
      app: app,
      showLabel: labels,
      onLaunch: _launch,
      // A hidden app is opened, not carried onto home.
      onHold: _search.isHidden(app) ? null : _hold,
    );
    return _ReflowTile(
      key: ValueKey(app.id),
      motion: _reflowProgress,
      offset: () => _reflow.offsetOf(app.id),
      scale: () => _reflow.scaleOf(app.id),
      child: _searching && first ? HomeDrawerFoundPill(child: tile) : tile,
    );
  }

  /// The Recent row, its word and a line under it, before every app.
  List<Widget> _recentSlivers(
    List<HomeGridItem> apps,
    HomeDrawerMetrics metrics,
    HomeDrawerSpaces spaces,
  ) {
    final recent = homeDrawerRecentApps(
      ref.watch(applicationRecentsProvider),
      apps,
      limit: math.min(_columns, HomeDrawerMetrics.recentCount),
    );
    if (recent.isEmpty) return const [];
    final sides = EdgeInsets.symmetric(horizontal: _edge);
    return [
      SliverPadding(
        padding: sides,
        sliver: const SliverToBoxAdapter(child: HomeDrawerRecentLabel()),
      ),
      SliverPadding(
        padding: sides,
        sliver: SliverGrid(
          gridDelegate: _gridDelegate(
            metrics,
            rowGap: 0,
            labels: spaces.labels,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => HomeDrawerAppTile(
              key: ValueKey('recent:${recent[index].id}'),
              app: recent[index],
              showLabel: spaces.labels,
              onLaunch: _launch,
              onHold: _hold,
            ),
            childCount: recent.length,
            addRepaintBoundaries: false,
          ),
        ),
      ),
      SliverPadding(
        padding: sides,
        sliver: const SliverToBoxAdapter(child: HomeDrawerSectionLine()),
      ),
    ];
  }

  /// The photos a search found, above the apps. Space yields first: with no
  /// room for a row of photos, the line between apps and photos keeps only a
  /// hairline's gap.
  List<Widget> _photoSlivers(
    PhotoSection section,
    List<HomeGridItem> apps,
    HomeDrawerMetrics metrics,
    HomeDrawerSpaces spaces,
    double keyboardHeight,
    double belowStatusBar,
  ) {
    // The list's height above the field, less the apps and their line: the
    // room a row of photos has without scrolling.
    var room =
        _size.height -
        belowStatusBar -
        spaces.top -
        _footRoom(keyboardHeight) -
        (apps.isEmpty ? 0 : _tileHeight + 2 * metrics.sectionGap + 1);
    var lineGap = metrics.sectionGap;
    if (apps.isNotEmpty && room < HomeDrawerPhotoMetrics.minTile) {
      lineGap = HomeDrawerPhotoMetrics.of(context).gap;
      room += 2 * (metrics.sectionGap - lineGap);
    }
    return photoSlivers(
      context,
      section: section,
      edge: _edge,
      width: _size.width,
      afterApps:
          apps.isNotEmpty || (likeThis == null && _search.hits.isNotEmpty),
      appColumns: _columns,
      appTileWidth:
          (_size.width - 2 * _edge - (_columns - 1) * metrics.columnGap) /
          _columns,
      thumbnails: photoThumbnails,
      onOpen: (hit, tile) => unawaited(openPhoto(hit, tile)),
      onMore: showMorePhotos,
      enterKey: enterPhotoKey,
      room: room,
      lineGap: lineGap,
    );
  }

  /// What the launcher sources found, after the apps, and the line when
  /// nothing is found at all.
  List<Widget> _hitSlivers(
    List<HomeGridItem> apps,
    HomeDrawerMetrics metrics, {
    required bool photosFound,
  }) {
    final hits = likeThis == null ? _search.hits : const <LauncherSourceHit>[];
    final sides = EdgeInsets.symmetric(horizontal: _edge);
    // Nothing found waits for the photos, which may still find something.
    final nothing =
        apps.isEmpty && hits.isEmpty && !photosFound && !photosPending;
    return [
      if (nothing)
        SliverToBoxAdapter(
          child: HomeDrawerNothingFound(text: nothingFoundText(context)),
        ),
      if (hits.isNotEmpty) ...[
        if (apps.isNotEmpty)
          SliverPadding(
            padding: sides,
            sliver: const SliverToBoxAdapter(child: HomeDrawerSectionLine()),
          ),
        SliverPadding(
          padding: sides,
          // A source's results keep their names: their icons are often one
          // plugin's own, the same for each.
          sliver: SliverGrid(
            gridDelegate: _gridDelegate(
              metrics,
              rowGap: metrics.rowGap,
              labels: true,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => HomeDrawerHitTile(
                key: ValueKey(hits[index].key),
                hit: hits[index],
                onTap: () => _activate(hits[index]),
              ),
              childCount: hits.length,
              addRepaintBoundaries: false,
            ),
          ),
        ),
      ],
    ];
  }

  /// The apps the list no longer shows, shrinking where they were.
  Widget _leavingTiles(bool labels) => IgnorePointer(
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: Stack(
          children: [
            for (final tile in _reflow.leaving)
              Positioned.fromRect(
                key: ValueKey(tile.item.id),
                rect: tile.rect,
                child: _ReflowTile(
                  motion: _reflowProgress,
                  offset: () => Offset.zero,
                  scale: () => _reflow.leavingScale(tile),
                  child: HomeDrawerAppFace(app: tile.item, showLabel: labels),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  // The whole layer rides, so its bounds follow the field up and touches
  // reach it over the keyboard.
  Widget _searchBar() => KeyboardRide(
    clearance: _barClearance,
    gap: _barKeyboardGap,
    child: Padding(
      padding: EdgeInsets.fromLTRB(_edge, 0, _edge, _barClearance),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: HomeDrawerSearchBar.maxWidth,
          ),
          child: Listener(
            onPointerDown: (event) {
              if (_pointer == null) _barDown = event.position;
            },
            child: HomeDrawerSearchBar(
              controller: _search.controller,
              focusNode: _search.focus,
              onSubmit: _openFirst,
              // Without the photo service, upstream's words.
              placeholder: photosOn
                  ? context.l10n.homeDrawerSearchAppsAndPhotos
                  : null,
              likeThis: likeThisChip(context),
              onLeaveLikeThis: leaveLikeThis,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Paints [child] away from its place by [offset] and [scale]d about its
/// centre, both read again whenever [motion] ticks, into the picture around
/// it: no layer of its own, nor any build or layout.
class _ReflowTile extends SingleChildRenderObjectWidget {
  const _ReflowTile({
    super.key,
    required this.motion,
    required this.offset,
    required this.scale,
    required super.child,
  });

  final Listenable motion;
  final ValueGetter<Offset> offset;
  final ValueGetter<double> scale;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReflowTile(motion, offset, scale);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderReflowTile)
      ..motion = motion
      ..offsetOf = offset
      ..scaleOf = scale
      ..markNeedsPaint();
  }
}

class _RenderReflowTile extends RenderProxyBox {
  _RenderReflowTile(this._motion, this.offsetOf, this.scaleOf);

  Listenable _motion;
  ValueGetter<Offset> offsetOf;
  ValueGetter<double> scaleOf;

  set motion(Listenable value) {
    if (identical(value, _motion)) return;
    if (attached) _motion.removeListener(markNeedsPaint);
    _motion = value;
    if (attached) _motion.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _motion.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _motion.removeListener(markNeedsPaint);
    super.detach();
  }

  /// Null in its place at its size.
  Matrix4? get _transform {
    final offset = offsetOf();
    final scale = scaleOf();
    if (offset == Offset.zero && scale == 1) return null;
    final centre = size.center(Offset.zero);
    return Matrix4.translationValues(
      offset.dx + centre.dx * (1 - scale),
      offset.dy + centre.dy * (1 - scale),
      0,
    )..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (scaleOf() <= 0) return;
    final transform = _transform;
    if (transform == null) {
      super.paint(context, offset);
    } else {
      context.pushTransform(needsCompositing, offset, transform, super.paint);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final transform = _transform;
    if (transform == null) {
      return super.hitTestChildren(result, position: position);
    }
    return result.addWithPaintTransform(
      transform: transform,
      position: position,
      hitTest: (result, position) =>
          super.hitTestChildren(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_transform case final own?) transform.multiply(own);
  }
}

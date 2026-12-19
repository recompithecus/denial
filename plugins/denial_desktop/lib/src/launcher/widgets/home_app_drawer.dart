import 'package:flutter/gestures.dart'
    show LongPressGestureRecognizer, TapGestureRecognizer, VelocityTracker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/launcher.dart' show LauncherSourceHit;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/rendering.dart' show CompositedTranslation;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import '../../features/default_shell/panel_composition.dart'
    show launcherSourcesProvider;
import '../../state/osk_split.dart';
import '../../state/reference_shell_controller.dart';
import '../../state/reference_shell_metrics.dart';
import '../../widgets/mobile_ui_metrics.dart';
import '../home_drawer_search.dart';
import '../home_grid_geometry.dart';
import 'home_app_tile.dart';
import 'home_drawer_metrics.dart';
import 'home_drawer_results.dart';
import 'home_drawer_scroll_view.dart';
import 'home_drawer_search_field.dart';
import 'home_grid_page.dart' show HomeSlidingTile;
import 'home_tiles.dart';

/// Every app, by name: those on home, folders opened, and those taken off
/// it, in a full-screen glass sheet that rises from the bottom as
/// [openness] goes from 0 to 1. Pulled down from the top of its list, it
/// follows the finger up and down until the finger lifts, and [onDrag] and
/// [onDragEnd] report it. A hold on an app hands it to [onHold].
/// The keyboard as the drawer sees it: whether it is up, and what sets its
/// height ([ReferenceShellMetrics.edgePanelHeight]).
typedef _Keyboard = ({bool up, bool shortcuts, bool split});

final _keyboardProvider = Provider.autoDispose<_Keyboard>((ref) {
  final (up, shortcuts) = ref.watch(
    referenceShellProvider.select(
      (state) => (state.edgePanelVisible, state.oskShortcuts),
    ),
  );
  return (up: up, shortcuts: shortcuts, split: ref.watch(oskSplitProvider));
});

class HomeAppDrawer extends StatefulWidget {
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
  State<HomeAppDrawer> createState() => _HomeAppDrawerState();
}

class _HomeAppDrawerState extends State<HomeAppDrawer> {
  final _scroll = ScrollController();
  final _translation = ValueNotifier(Offset.zero);
  double _height = 0;
  late bool _offstage;

  /// The search field at the top and what it finds.
  final _search = HomeDrawerSearch();

  /// The first app a search found: Enter opens it from here.
  final _firstFound = GlobalKey(debugLabel: 'home-drawer-first-found');

  /// Whether the keyboard is up, and how tall it stands.
  ProviderSubscription<_Keyboard>? _keyboard;

  /// The finger that moves the list, or the sheet once it pulls.
  int? _pointer;

  /// The list was at its top and the finger moved down: the finger holds
  /// the sheet, and the list stays still, until it lifts.
  bool _pulling = false;
  late VelocityTracker _velocity;

  late final _physics = _SheetPullPhysics(pulling: () => _pulling);

  List<HomeGridItem?>? _sortedSlots;
  List<HomeGridItem>? _sortedOffHome;
  Locale? _sortedLocale;
  List<HomeGridItem> _sortedApps = const [];

  @override
  void initState() {
    super.initState();
    _offstage = widget.openness.value == 0;
    widget.openness.addListener(_syncOpenness);
    _syncTranslation();
    _search.addListener(_searched);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboard ??= _container.listen(
      _keyboardProvider,
      (_, _) => setState(() {}),
    );
    _search.sources = _container.read(launcherSourcesProvider);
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
    _translation.value = Offset(0, (1 - widget.openness.value) * _height);
  }

  void _syncOpenness() {
    _syncTranslation();
    final offstage = widget.openness.value == 0;
    if (offstage != _offstage && mounted) {
      setState(() => _offstage = offstage);
      // Closed, the drawer forgets its search.
      if (offstage) _endSearch();
    }
  }

  List<HomeGridItem> _appsFor(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    if (identical(_sortedSlots, widget.slots) &&
        identical(_sortedOffHome, widget.offHome) &&
        _sortedLocale == locale) {
      return _sortedApps;
    }
    _sortedSlots = widget.slots;
    _sortedOffHome = widget.offHome;
    _sortedLocale = locale;
    final names = {
      for (final app in [
        ...HomeGridLayout.appsIn(widget.slots),
        ...widget.offHome,
      ])
        app: HomeAppTile.nameOf(context, app).toLowerCase(),
    };
    _sortedApps = names.keys.toList()
      ..sort((a, b) => names[a]!.compareTo(names[b]!));
    return _sortedApps;
  }

  @override
  void dispose() {
    widget.openness.removeListener(_syncOpenness);
    _keyboard?.close();
    _search
      ..removeListener(_searched)
      ..dispose();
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

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _velocity.addPosition(event.timeStamp, event.position);
    if (!_pulling &&
        event.delta.dy > 0 &&
        _scroll.hasClients &&
        _scroll.position.pixels <= _scroll.position.minScrollExtent) {
      _pulling = true;
      _hideKeyboard();
    }
    if (_pulling) widget.onDrag(event.delta.dy);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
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
    widget.onHold(app, tileRect, global);
  }

  // Search -------------------------------------------------------------------

  ProviderContainer get _container =>
      ProviderScope.containerOf(context, listen: false);

  /// The drawer's apps that the search finds; all of them while nothing is
  /// typed.
  List<HomeGridItem> _found(BuildContext context) {
    _search.index(
      _appsFor(context),
      (app) => HomeDrawerSearch.describe(context, app),
    );
    return _search.apps;
  }

  void _searched() {
    // What is found starts at the top, under the field.
    if (_scroll.hasClients && _scroll.position.pixels != 0) _scroll.jumpTo(0);
    if (mounted) setState(() {});
  }

  /// Lets go of the field and closes its keyboard.
  void _hideKeyboard() {
    if (!_search.focus.hasFocus) return;
    _search.focus.unfocus();
    _container.read(referenceShellProvider.notifier).closeEdgePanel();
  }

  void _endSearch() {
    _hideKeyboard();
    _search.reset();
  }

  /// Back closes the keyboard, then empties the search, then closes the
  /// drawer.
  void _back() {
    if (_container.read(referenceShellProvider).edgePanelVisible) {
      _search.focus.unfocus();
      _container.read(referenceShellProvider.notifier).closeEdgePanel();
    } else if (_search.active) {
      _search.clear();
    } else {
      _close();
    }
  }

  /// Closes the drawer as a downward fling does.
  void _close() => widget.onDragEnd(_closingFling);
  static const double _closingFling = 10000;

  /// Enter opens the first thing found: an app, or else what a plugin found.
  void _openFirst() {
    if (!_search.active) return;
    if (_search.apps.firstOrNull case final app?) {
      final tile = _firstFound.currentContext;
      final rect = tile == null ? null : _DrawerTile._rectOf(tile);
      if (rect != null) widget.onLaunch(app, HomeTileMetrics.iconRectIn(rect));
    } else if (_search.hits.firstOrNull case final hit?) {
      _activate(hit);
    }
  }

  void _activate(LauncherSourceHit hit) {
    _close();
    hit.result.onActivate();
  }

  Key _tileKey(int index, HomeGridItem app) =>
      index == 0 && _search.active ? _firstFound : ValueKey(app.id);

  /// Space under the last row: above the keyboard while it is up, so what
  /// was found stays in view; else above the home gesture pill.
  double _bottom(BuildContext context) {
    final keyboard = _keyboard!.read();
    if (!keyboard.up) {
      return MediaQuery.viewPaddingOf(context).bottom +
          HomeDrawerMetrics.pillArea;
    }
    return ReferenceShellMetrics.edgePanelHeight(
          MediaQuery.sizeOf(context),
          shortcuts: keyboard.shortcuts,
          split: keyboard.split,
        ) +
        HomeDrawerMetrics.aboveKeyboard;
  }

  /// The search field, which stays while the list scrolls under it.
  Widget _header(BuildContext context, double edge) {
    return ColoredBox(
      color: _backing,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          edge,
          MediaQuery.viewPaddingOf(context).top + HomeDrawerMetrics.top,
          edge,
          HomeDrawerMetrics.belowField,
        ),
        child: HomeDrawerSearchField(search: _search, onSubmit: _openFirst),
      ),
    );
  }

  /// What the launcher sources found, after the apps, and the line when
  /// nothing is found at all.
  List<Widget> _hitSlivers(List<HomeGridItem> apps, double edge) {
    final hits = _search.hits;
    final sides = EdgeInsets.symmetric(horizontal: edge);
    return [
      if (_search.active && apps.isEmpty && hits.isEmpty)
        const SliverToBoxAdapter(child: HomeDrawerNothingFound()),
      if (hits.isNotEmpty) ...[
        if (apps.isNotEmpty)
          SliverPadding(
            padding: sides,
            sliver: const SliverToBoxAdapter(child: HomeDrawerSectionLine()),
          ),
        SliverPadding(
          padding: sides,
          sliver: SliverGrid(
            gridDelegate: _gridFor(widget.columns),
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

  static SliverGridDelegate _gridFor(int columns) =>
      SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: HomeGridLayout.minTileHeight,
        mainAxisSpacing: HomeDrawerMetrics.rowGap,
        crossAxisSpacing: HomeGridLayout.gridGap,
      );

  // Dark like the wallpaper under home: the labels are white.
  static final Color _backing = ShellMediaColors.darkness.withValues(
    alpha: MobileUiMetrics.sheetDarkness,
  );

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final bottom = _bottom(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final apps = _found(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (_height != height) {
          _height = height;
          _syncTranslation();
        }
        final edge = HomeDrawerMetrics.edgeFor(constraints.maxWidth);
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
            child: Semantics(
              container: true,
              label: context.l10n.homeDrawerSemantics,
              child: ShellBackdropBlur(
                separateChild: true,
                blur: theme.effectivePanelOpacity < 1.0,
                borderRadius: BorderRadius.zero,
                // Paint the dark backing inside the scroll viewport via
                // DecoratedSliver so the entire drawer foreground (backing +
                // icons + labels) lands in RenderViewport's single full-screen
                // PictureLayer. The engine then automatically isolates it from
                // the status bar and places it on the GPU once for the whole
                // slide.
                child: Listener(
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: HomeDrawerScrollView(
                    header: _header(context, edge),
                    onBack: _back,
                    onUserScroll: _hideKeyboard,
                    controller: _scroll,
                    physics: _physics,
                    slivers: [
                      DecoratedSliver(
                        decoration: BoxDecoration(
                          // Dark like the wallpaper under home: the labels are white.
                          color: ShellMediaColors.darkness.withValues(
                            alpha: MobileUiMetrics.sheetDarkness,
                          ),
                        ),
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            SliverPadding(
                              padding: EdgeInsets.symmetric(horizontal: edge),
                              sliver: SliverGrid(
                                gridDelegate: _gridFor(widget.columns),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) => _DrawerTile(
                                    key: _tileKey(index, apps[index]),
                                    app: apps[index],
                                    onLaunch: widget.onLaunch,
                                    onHold: _hold,
                                  ),
                                  childCount: apps.length,
                                  addRepaintBoundaries: false,
                                ),
                              ),
                            ),
                            ..._hitSlivers(apps, edge),
                            SliverToBoxAdapter(child: SizedBox(height: bottom)),
                            const SliverFillRemaining(
                              hasScrollBody: false,
                              child: SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The list's scrolling, held still while the finger pulls the sheet. A
/// list shorter than the screen still takes the drag.
class _SheetPullPhysics extends ClampingScrollPhysics {
  const _SheetPullPhysics({required this.pulling, super.parent});

  final bool Function() pulling;

  @override
  _SheetPullPhysics applyTo(ScrollPhysics? ancestor) =>
      _SheetPullPhysics(pulling: pulling, parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      pulling() ? 0 : super.applyPhysicsToUserOffset(position, offset);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) => pulling() ? null : super.createBallisticSimulation(position, velocity);
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    super.key,
    required this.app,
    required this.onLaunch,
    required this.onHold,
  });

  final HomeGridItem app;
  final void Function(HomeGridItem app, Rect iconRect) onLaunch;
  final void Function(HomeGridItem app, Rect tileRect, Offset global) onHold;

  /// The tile, in global coordinates.
  static Rect? _rectOf(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (tap) => tap.onTap = () {
                final rect = _rectOf(context);
                if (rect != null) {
                  onLaunch(app, HomeTileMetrics.iconRectIn(rect));
                }
              },
            ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
                duration: HomeSlidingTile.holdDuration,
              ),
              (hold) => hold.onLongPressStart = (details) {
                final rect = _rectOf(context);
                if (rect != null) onHold(app, rect, details.globalPosition);
              },
            ),
      },
      child: HomeGridItemCard(item: app, allowMerge: false),
    );
  }
}

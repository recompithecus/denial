import 'package:flutter/gestures.dart'
    show LongPressGestureRecognizer, TapGestureRecognizer, VelocityTracker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/launcher.dart'
    show LauncherApplication, LauncherSourceHit;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/rendering.dart' show CompositedTranslation;
import 'package:denial_flutter_sdk/shell_theme.dart';

import '../../features/default_shell/panel_composition.dart'
    show launcherSourcesProvider;
import '../../state/reference_shell_controller.dart';
import '../../widgets/mobile_ui_metrics.dart';
import '../home_drawer_search.dart';
import 'home_app_tile.dart';
import 'home_drawer_keyboard.dart';
import 'home_drawer_metrics.dart';
import 'home_drawer_recent.dart';
import 'home_drawer_results.dart';
import 'home_drawer_scroll_view.dart';
import 'home_drawer_search_field.dart';
import 'home_drawer_tile.dart';
import 'home_grid_page.dart' show HomeSlidingTile;
import 'home_item_icon.dart';
import 'home_tiles.dart';

/// Every app, by name: those on home, folders opened, and those taken off
/// it, in a full-screen sheet that rises from the bottom as [openness] goes
/// from 0 to 1. The search field sits at the bottom, by the thumb, and
/// rides up with the keyboard; what a search finds grows up from it, the
/// best match next to it on a pill of the accent. Above the list, without
/// a search, a Recent row shows the apps opened last. Pulled down from the
/// top of its list, the sheet follows the finger until it lifts, and
/// [onDrag] and [onDragEnd] report it. A hold on an app hands it to
/// [onHold].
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
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _translation = ValueNotifier(Offset.zero);
  double _height = 0;
  late bool _offstage;

  /// Fully open: the moment the keyboard may come with the drawer.
  bool _open = false;

  /// The search field at the bottom and what it finds.
  final _search = HomeDrawerSearch();

  /// The first app a search found: Enter opens it from here.
  final _firstFound = GlobalKey(debugLabel: 'home-drawer-first-found');

  /// Whether the keyboard is up, and how tall it stands.
  ProviderSubscription<HomeDrawerKeyboard>? _keyboard;

  /// How far the keyboard has risen; the field rides on it.
  late final HomeDrawerKeyboardRise _rise;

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
    _open = widget.openness.value >= 1;
    widget.openness.addListener(_syncOpenness);
    _syncTranslation();
    _search.addListener(_searched);
    final shell = ref.read(referenceShellProvider.notifier);
    _rise = HomeDrawerKeyboardRise(
      vsync: this,
      drag: shell.edgePanelDrag,
      up: ref.read(referenceShellProvider).edgePanelVisible,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboard ??= _container.listen(homeDrawerKeyboardProvider, (_, next) {
      _rise.settle(
        up: next.up,
        instant: MediaQuery.disableAnimationsOf(context),
      );
      setState(() {});
    });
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
    final value = widget.openness.value;
    final offstage = value == 0;
    if (offstage != _offstage && mounted) {
      setState(() => _offstage = offstage);
      // Closed, the drawer forgets its search.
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

  /// With the user's Keyboard with the drawer on, the field takes focus and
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
    _rise.dispose();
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

  /// The list shows its top: a finger moving down there pulls the sheet. A
  /// search's list runs from the bottom, so its top is its far end.
  bool get _atTop {
    if (!_scroll.hasClients) return true;
    final position = _scroll.position;
    return _search.active
        ? position.pixels >= position.maxScrollExtent
        : position.pixels <= position.minScrollExtent;
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _velocity.addPosition(event.timeStamp, event.position);
    if (!_pulling && event.delta.dy > 0 && _atTop) {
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

  /// The drawer's apps that the search finds, then the hidden ones it
  /// finds; all the shown apps while nothing is typed.
  List<HomeGridItem> _found(BuildContext context) {
    LauncherApplication describe(HomeGridItem app) =>
        HomeDrawerSearch.describe(context, app);
    final hidden = ref.watch(homeDrawerHiddenAppsProvider).asData?.value;
    _search
      ..index(_appsFor(context), describe)
      ..indexHidden(hidden ?? const [], describe);
    return _search.apps;
  }

  void _searched() {
    // What is found starts next to the field.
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
      if (rect != null) {
        widget.onLaunch(app, HomeDrawerMetrics.of(context).iconRectIn(rect));
      }
    } else if (_search.hits.firstOrNull case final hit?) {
      _activate(hit);
    }
  }

  void _activate(LauncherSourceHit hit) {
    _close();
    hit.result.onActivate();
  }

  // Layout -------------------------------------------------------------------

  /// The spaces and whether names show, for a drawer [size] with the
  /// keyboard as it is. Space yields first: when one row of named icons does
  /// not fit between the status bar and the field above the keyboard (a
  /// turned phone), the gaps around the list and the field go; when even
  /// then it does not fit, the names go. Nothing else is taken away.
  _DrawerSpaces _spacesFor(BuildContext context, Size size, bool labels) {
    final metrics = HomeDrawerMetrics.of(context);
    final keyboard = _keyboard!.read();
    final keyboardHeight = keyboard.up
        ? homeDrawerKeyboardHeight(size, keyboard)
        : 0.0;
    final roomy = _DrawerSpaces(
      top: metrics.top,
      aboveField: metrics.aboveField,
      aboveKeyboard: metrics.aboveKeyboard,
      labels: labels,
    );
    if (!keyboard.up) return roomy;
    final fixed =
        MobileUiMetrics.belowStatusBar(context) +
        metrics.fieldHeight +
        keyboardHeight;
    final room = size.height - fixed;
    if (room - roomy.gaps >= metrics.tileHeight(labels: labels)) return roomy;
    final tight = _DrawerSpaces(
      top: 0,
      aboveField: 0,
      aboveKeyboard: 0,
      labels: labels,
    );
    if (room >= metrics.tileHeight(labels: labels)) return tight;
    return tight.withoutLabels();
  }

  /// The grid's columns, for the width the last layout gave it.
  int _columns = 4;

  SliverGridDelegate _gridFor(double rowGap, {bool labels = true}) {
    final metrics = HomeDrawerMetrics.of(context);
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: _columns,
      mainAxisExtent: metrics.tileHeight(labels: labels),
      mainAxisSpacing: rowGap,
      crossAxisSpacing: metrics.columnGap,
    );
  }

  /// The field, over the space that keeps it above the gesture pill, or
  /// above the keyboard while it rises.
  Widget _footer(BuildContext context, double edge, _DrawerSpaces spaces) {
    final metrics = HomeDrawerMetrics.of(context);
    final size = MediaQuery.sizeOf(context);
    final keyboard = _keyboard!.read();
    final resting = MediaQuery.viewPaddingOf(context).bottom + metrics.pillArea;
    final raised =
        homeDrawerKeyboardHeight(size, (
          up: true,
          shortcuts: keyboard.shortcuts,
          split: keyboard.split,
        )) +
        spaces.aboveKeyboard;
    final field = HomeDrawerSearchField(search: _search, onSubmit: _openFirst);
    return ColoredBox(
      color: MobileUiMetrics.sheetBacking(ShellTheme.of(context)),
      child: AnimatedBuilder(
        animation: _rise.controller,
        builder: (context, field) => Padding(
          padding: EdgeInsets.fromLTRB(
            edge,
            spaces.aboveField,
            edge,
            resting + (raised - resting) * _rise.value,
          ),
          child: field,
        ),
        child: field,
      ),
    );
  }

  /// The Recent row, its word and a line under it, before every app.
  List<Widget> _recentSlivers(
    BuildContext context,
    List<HomeGridItem> apps,
    double edge,
    _DrawerSpaces spaces,
  ) {
    final columns = _columns;
    final recent = homeDrawerRecentApps(
      ref.watch(applicationRecentsProvider),
      apps,
      limit: columns < HomeDrawerMetrics.recentCount
          ? columns
          : HomeDrawerMetrics.recentCount,
    );
    if (recent.isEmpty) return const [];
    final sides = EdgeInsets.symmetric(horizontal: edge);
    return [
      SliverPadding(
        padding: sides,
        sliver: const SliverToBoxAdapter(child: HomeDrawerRecentLabel()),
      ),
      SliverPadding(
        padding: sides,
        sliver: SliverGrid(
          gridDelegate: _gridFor(0, labels: spaces.labels),
          delegate: SliverChildBuilderDelegate(
            (context, index) => _DrawerTile(
              key: ValueKey('recent:${recent[index].id}'),
              app: recent[index],
              showLabel: spaces.labels,
              onLaunch: widget.onLaunch,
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

  /// What the launcher sources found, after the apps, and the line when
  /// nothing is found at all.
  List<Widget> _hitSlivers(
    List<HomeGridItem> apps,
    double edge,
    double rowGap,
  ) {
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
          // A source's results keep their names: their icons are often one
          // plugin's own, the same for each.
          sliver: SliverGrid(
            gridDelegate: _gridFor(rowGap),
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

  Widget _appTile(
    BuildContext context,
    List<HomeGridItem> apps,
    int index,
    bool labels,
  ) {
    final app = apps[index];
    final first = index == 0 && _search.active;
    final tile = _DrawerTile(
      key: first ? _firstFound : ValueKey(app.id),
      app: app,
      showLabel: labels,
      onLaunch: widget.onLaunch,
      // A hidden app is opened, not carried onto home.
      onHold: _search.isHidden(app) ? null : _hold,
    );
    return first ? HomeDrawerFoundPill(child: tile) : tile;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final apps = _found(context);
    final showLabels = ref.watch(
      homeGridControllerProvider.select(
        (value) => value.asData?.value.showLabels ?? true,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (_height != height) {
          _height = height;
          _syncTranslation();
        }
        final metrics = HomeDrawerMetrics.of(context);
        final edge = metrics.edgeFor(constraints.maxWidth);
        _columns = metrics.columnsFor(
          constraints.maxWidth - 2 * edge,
          widget.columns,
        );
        final spaces = _spacesFor(context, constraints.biggest, showLabels);
        final searching = _search.active;
        final backing = MobileUiMetrics.sheetBacking(theme);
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
                // PictureLayer.
                child: Listener(
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: HomeDrawerScrollView(
                    top: ColoredBox(
                      color: backing,
                      child: SizedBox(
                        width: double.infinity,
                        height: MobileUiMetrics.belowStatusBar(context),
                      ),
                    ),
                    footer: _footer(context, edge, spaces),
                    onBack: _back,
                    onUserScroll: _hideKeyboard,
                    reverse: searching,
                    controller: _scroll,
                    physics: _physics,
                    slivers: [
                      DecoratedSliver(
                        decoration: BoxDecoration(color: backing),
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            // Under the status bar, or above the field
                            // while a search runs the list from the bottom.
                            SliverToBoxAdapter(
                              child: SizedBox(height: spaces.top),
                            ),
                            if (!searching)
                              ..._recentSlivers(context, apps, edge, spaces),
                            SliverPadding(
                              padding: EdgeInsets.symmetric(horizontal: edge),
                              sliver: SliverGrid(
                                gridDelegate: _gridFor(
                                  metrics.rowGap,
                                  labels: spaces.labels,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) => _appTile(
                                    context,
                                    apps,
                                    index,
                                    spaces.labels,
                                  ),
                                  childCount: apps.length,
                                  addRepaintBoundaries: false,
                                ),
                              ),
                            ),
                            ..._hitSlivers(apps, edge, metrics.rowGap),
                            // The far end's gap.
                            SliverToBoxAdapter(
                              child: SizedBox(height: spaces.top),
                            ),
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

/// The gaps around the drawer's list and field, and whether names show.
class _DrawerSpaces {
  const _DrawerSpaces({
    required this.top,
    required this.aboveField,
    required this.aboveKeyboard,
    required this.labels,
  });

  final double top;
  final double aboveField;
  final double aboveKeyboard;
  final bool labels;

  double get gaps => 2 * top + aboveField + aboveKeyboard;

  _DrawerSpaces withoutLabels() => _DrawerSpaces(
    top: top,
    aboveField: aboveField,
    aboveKeyboard: aboveKeyboard,
    labels: false,
  );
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
    this.showLabel = true,
  });

  final HomeGridItem app;
  final bool showLabel;
  final void Function(HomeGridItem app, Rect iconRect) onLaunch;

  /// Null: a hold does nothing (an app the user hid).
  final void Function(HomeGridItem app, Rect tileRect, Offset global)? onHold;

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
    final hold = onHold;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (tap) => tap.onTap = () {
                final rect = _rectOf(context);
                if (rect != null) {
                  onLaunch(app, HomeDrawerMetrics.of(context).iconRectIn(rect));
                }
              },
            ),
        if (hold != null)
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: HomeSlidingTile.holdDuration,
                ),
                (recognizer) => recognizer.onLongPressStart = (details) {
                  final rect = _rectOf(context);
                  if (rect != null) hold(app, rect, details.globalPosition);
                },
              ),
      },
      child: HomeDrawerMetrics.of(context).ownTiles
          ? HomeDrawerTileFace(
              icon: HomeItemIcon(item: app),
              name: HomeAppTile.nameOf(context, app),
              showLabel: showLabel,
            )
          : HomeGridItemCard(
              item: app,
              allowMerge: false,
              showLabel: showLabel,
            ),
    );
  }
}

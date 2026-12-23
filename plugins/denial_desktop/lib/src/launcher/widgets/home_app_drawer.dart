import 'dart:async';

import 'package:flutter/gestures.dart' show VelocityTracker;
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
import '../photos/home_drawer_photo_search.dart';
import '../photos/home_drawer_photo_slivers.dart';
import '../photos/home_drawer_photo_tiles.dart';
import 'home_app_tile.dart';
import 'home_drawer_keyboard.dart';
import 'home_drawer_metrics.dart';
import 'home_drawer_parts.dart';
import 'home_drawer_recent.dart';
import 'home_drawer_results.dart';
import 'home_drawer_scroll_view.dart';
import 'home_drawer_search_field.dart';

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
    with SingleTickerProviderStateMixin, HomeDrawerPhotoSearch<HomeAppDrawer> {
  final _scroll = ScrollController();

  /// The box the drawer's layers are laid out in: a preview grows in it.
  final _stack = GlobalKey(debugLabel: 'home-drawer-stack');

  @override
  HomeDrawerSearch get drawerSearch => _search;

  @override
  ScrollController get drawerScroll => _scroll;

  @override
  GlobalKey get drawerStackKey => _stack;

  @override
  void hideDrawerKeyboard() => _hideKeyboard();

  @override
  void closeDrawer() => _close();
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

  late final _physics = HomeSheetPullPhysics(pulling: () => _pulling);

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
    initPhotoSearch();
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
    disposePhotoSearch();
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
    return _searching
        ? position.pixels >= position.maxScrollExtent
        : position.pixels <= position.minScrollExtent;
  }

  /// Results show: words typed, or photos like one.
  bool get _searching => _search.active || likeThis != null;

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    // A preview takes its own pull: it closes, not the drawer.
    if (preview != null) return;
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
    photoQueryChanged();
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
    endPhotoSearch();
  }

  /// Back closes a photo's preview, then the keyboard, then More like this
  /// (back to the preview it came from), then empties the search, then
  /// closes the drawer.
  void _back() {
    if (preview != null) {
      photoBack();
    } else if (_container.read(referenceShellProvider).edgePanelVisible) {
      _search.focus.unfocus();
      _container.read(referenceShellProvider.notifier).closeEdgePanel();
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

  /// Enter opens the first thing found: an app, or else what a plugin
  /// found, or else the best photo that clearly fits (never a closest one).
  void _openFirst() {
    if (!_searching) return;
    if (likeThis != null) {
      openEnterPhoto(photoSection(context, appsFound: false, columns: 0));
      return;
    }
    if (_search.apps.firstOrNull case final app?) {
      final tile = _firstFound.currentContext;
      final rect = tile == null ? null : HomeDrawerAppTile.rectOf(tile);
      if (rect != null) {
        widget.onLaunch(app, HomeDrawerMetrics.of(context).iconRectIn(rect));
      }
    } else if (_search.hits.firstOrNull case final hit?) {
      _activate(hit);
    } else {
      openEnterPhoto(photoSection(context, appsFound: false, columns: 0));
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
  HomeDrawerSpaces _spacesFor(BuildContext context, Size size, bool labels) {
    final metrics = HomeDrawerMetrics.of(context);
    final keyboard = _keyboard!.read();
    final keyboardHeight = keyboard.up
        ? homeDrawerKeyboardHeight(size, keyboard)
        : 0.0;
    final roomy = HomeDrawerSpaces(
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
    final tight = HomeDrawerSpaces(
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
  Widget _footer(BuildContext context, double edge, HomeDrawerSpaces spaces) {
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
    final field = HomeDrawerSearchField(
      search: _search,
      onSubmit: _openFirst,
      // Without the photo service, today's words.
      placeholder: photosOn ? context.l10n.homeDrawerSearchAppsAndPhotos : null,
      likeThis: likeThisChip(context),
      onLeaveLikeThis: leaveLikeThis,
    );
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
    HomeDrawerSpaces spaces,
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
            (context, index) => HomeDrawerAppTile(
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
    double rowGap, {
    bool photosFound = false,
  }) {
    final hits = likeThis == null ? _search.hits : const <LauncherSourceHit>[];
    final sides = EdgeInsets.symmetric(horizontal: edge);
    // Nothing found waits for the photos, which may still find something.
    final nothing =
        _searching &&
        apps.isEmpty &&
        hits.isEmpty &&
        !photosFound &&
        !photosPending;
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
    // The row's last place, when more apps are found than it holds.
    if (index == _rowApps(apps).length) {
      final more = apps.length - index;
      return HomeDrawerMoreTile(
        count: more,
        label: context.l10n.homeDrawerMoreApps(more),
        size: HomeDrawerMetrics.of(context).icon,
        onTap: () => setState(() => _appsExpanded = true),
      );
    }
    final tile = HomeDrawerAppTile(
      key: first ? _firstFound : ValueKey(app.id),
      app: app,
      showLabel: labels,
      onLaunch: widget.onLaunch,
      // A hidden app is opened, not carried onto home.
      onHold: _search.isHidden(app) ? null : _hold,
    );
    return first ? HomeDrawerFoundPill(child: tile) : tile;
  }

  /// With the photo service, a search shows one row of apps: the best
  /// first, and when more are found than fit, the row's last place is
  /// "+N", which shows them all, as without the service.
  bool _appsExpanded = false;
  String _appsQuery = '';

  List<HomeGridItem> _rowApps(List<HomeGridItem> apps) {
    if (!photosOn || !_search.active || _appsExpanded) return apps;
    return apps.length > _columns ? apps.sublist(0, _columns - 1) : apps;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (_appsQuery != _search.controller.text) {
      _appsQuery = _search.controller.text;
      _appsExpanded = false;
    }
    // More like this finds photos only.
    final found = _found(context);
    final apps = likeThis == null ? found : const <HomeGridItem>[];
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
        final searching = _searching;
        final shownApps = _rowApps(apps);
        final appCells =
            shownApps.length + (shownApps.length < apps.length ? 1 : 0);
        final appTileWidth =
            (constraints.maxWidth -
                2 * edge -
                (_columns - 1) * metrics.columnGap) /
            _columns;
        final section = searching
            ? photoSection(
                context,
                appsFound: apps.isNotEmpty,
                columns: HomeDrawerPhotoMetrics.of(context)
                    .columnsFor(constraints.maxWidth - 2 * edge),
              )
            : const PhotoSection();
        final overlay = photoPreviewLayer();
        // The list's height above the field, less the apps and their line:
        // the room a row of photos has without scrolling.
        final keyboard = _keyboard!.read();
        final under = keyboard.up
            ? homeDrawerKeyboardHeight(constraints.biggest, keyboard) +
                  spaces.aboveKeyboard
            : MediaQuery.viewPaddingOf(context).bottom + metrics.pillArea;
        var photoRoom =
            constraints.maxHeight -
            MobileUiMetrics.belowStatusBar(context) -
            metrics.fieldHeight -
            spaces.aboveField -
            under -
            2 * spaces.top -
            (apps.isEmpty
                ? 0
                : metrics.tileHeight(labels: spaces.labels) +
                      2 * metrics.sectionGap +
                      1);
        // Space yields first: with no room for a row of photos, the line
        // between apps and photos keeps only a hairline's gap.
        var lineGap = metrics.sectionGap;
        final photoMetrics = HomeDrawerPhotoMetrics.of(context);
        if (apps.isNotEmpty && photoRoom < HomeDrawerPhotoMetrics.minTile) {
          lineGap = photoMetrics.gap;
          photoRoom += 2 * (metrics.sectionGap - lineGap);
        }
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
                    key: _stack,
                    overlay: overlay,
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
                                  childCount: appCells,
                                  addRepaintBoundaries: false,
                                ),
                              ),
                            ),
                            ..._hitSlivers(
                              apps,
                              edge,
                              metrics.rowGap,
                              photosFound: !section.isEmpty,
                            ),
                            if (searching)
                              ...photoSlivers(
                                context,
                                section: section,
                                edge: edge,
                                width: constraints.maxWidth,
                                afterApps:
                                    apps.isNotEmpty ||
                                    (likeThis == null &&
                                        _search.hits.isNotEmpty),
                                appColumns: _columns,
                                appTileWidth: appTileWidth,
                                thumbnails: photoThumbnails,
                                onOpen: (hit, tile) =>
                                    unawaited(openPhoto(hit, tile)),
                                onMore: showMorePhotos,
                                enterKey: enterPhotoKey,
                                room: photoRoom,
                                lineGap: lineGap,
                              ),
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

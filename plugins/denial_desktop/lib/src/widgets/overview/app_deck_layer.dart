import 'package:denial_desktop/src/state/app_deck.dart';
import 'package:denial_desktop/src/state/reference_shell_metrics.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:motor/motor.dart' as motor;

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';

import 'overview_card_label.dart';
import '../../state/phone_split_layout.dart';
import '../phone_split_stage.dart';
import 'split_selection.dart';
import 'overview_chrome.dart';
import 'recents_stats_panel.dart';
import 'recents_card_room.dart';

part 'deck_card.dart';

/// Draws the open apps wherever the [deck] has them, while it presents:
/// switching, lifting into recents, recents itself, a card opening, and
/// recents leaving for home. At rest with an app filling the screen it draws
/// nothing, and the app's own stage shows the app.
///
/// In recents a tap opens a card, a card swiped up closes its app, a
/// sideways drag scrolls the row, and a tap beside the cards goes home.
class AppDeckLayer extends StatefulWidget {
  const AppDeckLayer({
    super.key,
    required this.deck,
    this.split,
    this.selection,
    this.onSplit,
    this.onCancelSplit,
    required this.windows,
    this.windowsOver = const <int, List<DenialWindow>>{},
    required this.recents,
    this.backdrop,
    required this.onPresentationChanged,
    this.onProgressChanged,
    required this.onCloseRecents,
    required this.onLeaveWindow,
    required this.onDismissWindow,
    required this.onOpenWindow,
    this.onMoveWindowToDesk,
    this.showSystemStats = false,
    this.statsOccluded,
  });

  final AppDeck deck;
  final SplitWindows? split;
  final DenialWindow? selection;
  final ValueChanged<DenialWindow>? onSplit;
  final VoidCallback? onCancelSplit;

  /// The open apps.
  final List<DenialWindow> windows;

  /// The windows drawn over an app on its card, such as its dialog, by app.
  final Map<int, List<DenialWindow>> windowsOver;

  /// Recents is open or opening, and takes touches.
  final bool recents;

  /// The scene behind recents, frosted once. Translucent apps draw slices of
  /// it as their glass instead of filtering the scene on every frame.
  final ValueListenable<FrostedBackdrop?>? backdrop;
  final ValueChanged<bool> onPresentationChanged;

  /// How far recents is open, for the launcher beneath.
  final ValueChanged<double>? onProgressChanged;
  final VoidCallback onCloseRecents;

  /// A card was thrown away and is leaving the screen.
  final ValueChanged<DenialWindow> onLeaveWindow;

  /// A thrown card has left the screen.
  final ValueChanged<DenialWindow> onDismissWindow;
  final ValueChanged<DenialWindow> onOpenWindow;

  /// Moves an app to the monitor beside the phone; none without a monitor.
  final ValueChanged<DenialWindow>? onMoveWindowToDesk;

  /// Whether to show live hardware charts once recents is fully open.
  final bool showSystemStats;

  /// True while another full-screen layer (such as the shade) covers recents.
  final ValueListenable<bool>? statsOccluded;

  @override
  State<AppDeckLayer> createState() => _AppDeckLayerState();
}

class _AppDeckLayerState extends State<AppDeckLayer> {
  /// How far a fling carries the recents row, in seconds of its speed.
  static const double _rowFlingProjection = 0.35;

  /// A fling coasts to its card for at least this long, in seconds; a card
  /// nearer than that is passed for the next one. Slower than the longest,
  /// a release springs to the nearest card instead.
  static const double _shortestGlide = 0.3;
  static const double _longestGlide = 1.1;

  /// A release this fast, in logical pixels per second, is a flick and
  /// reaches at least the next card it heads for: Launcher3's fling
  /// threshold, 500 dp/s.
  static const double _flickSpeed = 500;

  final _open = ValueNotifier(0.0);
  late final Animation<double> _openAnimation = Animation.fromValueListenable(
    _open,
  );
  late final Animation<double> _labelOpacity = Animation.fromValueListenable(
    _open,
    transformer: const Interval(0.7, 1).transform,
  );
  int? _menu;
  var _windows = <int, DenialWindow>{};
  final _poses = <int, ValueNotifier<WindowPose>>{};

  /// The apps drawn, back to front.
  List<int> _drawn = const <int>[];
  bool _presenting = false;
  bool _recentsFullyOpen = false;

  bool _rowDragging = false;
  double _rowDrag = 0;

  /// A touch stopped the recents row where it was.
  bool _rowCaught = false;

  @override
  void initState() {
    super.initState();
    _indexWindows();
    _recentsFullyOpen = _computeRecentsFullyOpen();
    widget.deck.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncGeometry();
  }

  /// The deck's geometry for this screen, theme and load.
  void _syncGeometry() {
    final theme = context.shellTheme;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final geometry = DeckGeometry(
      size: size,
      padding: padding,
      windowRadius: theme.windowRadius,
      switchRadius: theme.scaledRadius(18),
      ltr: Directionality.of(context) == TextDirection.ltr,
      room: recentsCardRoom(
        context,
        size: size,
        padding: padding,
        showsLoad: widget.showSystemStats,
      ),
    );
    if (geometry != widget.deck.geometry) {
      widget.deck.geometry = geometry;
      WidgetsBinding.instance.addPostFrameCallback((_) => _update());
    }
  }

  @override
  void didUpdateWidget(covariant AppDeckLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deck != oldWidget.deck) {
      oldWidget.deck.removeListener(_update);
      widget.deck.addListener(_update);
    }
    if (!identical(widget.windows, oldWidget.windows)) _indexWindows();
    if (!widget.recents || widget.onSplit == null) _menu = null;
    if (!widget.recents) _endRowDrag(null);
    final fullyOpen = _computeRecentsFullyOpen();
    if (fullyOpen != _recentsFullyOpen) {
      _recentsFullyOpen = fullyOpen;
    }
    // The load's room under the card comes and goes with it.
    if (widget.showSystemStats != oldWidget.showSystemStats) _syncGeometry();
  }

  @override
  void dispose() {
    widget.deck.removeListener(_update);
    for (final pose in _poses.values) {
      pose.dispose();
    }
    _open.dispose();
    super.dispose();
  }

  void _indexWindows() {
    _windows = {for (final window in widget.windows) window.objectId: window};
    _poses.removeWhere((id, pose) {
      if (_windows.containsKey(id)) return false;
      WidgetsBinding.instance.addPostFrameCallback((_) => pose.dispose());
      return true;
    });
  }

  bool _computeRecentsFullyOpen() {
    final deck = widget.deck;
    return widget.recents &&
        !deck.geometry.isEmpty &&
        !deck.open.moving &&
        !deck.open.held &&
        !deck.homeward.moving &&
        !deck.homeward.held &&
        deck.shown >= 0.999;
  }

  /// Poses every app from the deck's values, and draws those on screen
  /// newer in front of older, in the same order however the row moves.
  void _update() {
    if (!mounted) return;
    final deck = widget.deck;
    final shown = deck.shown;
    _open.value = shown;
    widget.onProgressChanged?.call(shown);
    final presenting = deck.presenting.value;
    final fullyOpen = _computeRecentsFullyOpen();
    final geometry = deck.geometry;
    final ids = <int>[];
    if (presenting && !geometry.isEmpty) {
      final screen = geometry.screen;
      // A card thrown away is drawn over the row that closes under it.
      for (final id in [...deck.order, ...deck.leaving]) {
        if (id == deck.hidden || !_windows.containsKey(id)) continue;
        final pose = deck.poseOf(id);
        (_poses[id] ??= ValueNotifier(pose)).value = pose;
        if (pose.rect.overlaps(screen)) ids.add(id);
      }
    }
    if (presenting != _presenting) {
      widget.onPresentationChanged(presenting);
    }
    if (presenting != _presenting ||
        fullyOpen != _recentsFullyOpen ||
        !listEquals(ids, _drawn)) {
      setState(() {
        _presenting = presenting;
        _recentsFullyOpen = fullyOpen;
        _drawn = ids;
      });
    }
  }

  // The recents row under the finger --------------------------------------

  void _catchRow(PointerDownEvent event) {
    final row = widget.deck.row;
    if (!widget.recents || !row.moving || row.held) return;
    row.grab();
    _rowCaught = true;
  }

  void _releaseCatch(PointerEvent event) {
    if (!_rowCaught || _rowDragging) return;
    _rowCaught = false;
    final row = widget.deck.row;
    if (row.held) {
      row.settle(_nearestCard(row.value), ShellSprings.appStrip);
    }
  }

  void _startRowDrag(DragStartDetails details) {
    final deck = widget.deck;
    if (!widget.recents || _menu != null || deck.length == 0) {
      return;
    }
    if (!deck.row.held) deck.row.grab();
    _rowDragging = true;
    _rowCaught = false;
    _rowDrag = 0;
  }

  void _moveRow(DragUpdateDetails details) {
    if (!_rowDragging) return;
    final deck = widget.deck;
    _rowDrag += details.delta.dx;
    final position = deck.row.grabbedAt + deck.geometry.rowDelta(_rowDrag, 1);
    deck.row.hold(_stretch(position));
  }

  /// A fling coasts on to the card nearest where it would come to rest, at
  /// least the next one it heads for, or runs past the first or last card
  /// and bounces back; a slow release springs to the nearest card.
  void _endRowDrag(DragEndDetails? details) {
    if (!_rowDragging) return;
    _rowDragging = false;
    final deck = widget.deck;
    final row = deck.row;
    final speed = details?.velocity.pixelsPerSecond.dx ?? 0;
    final rate = deck.geometry.rowDelta(speed, 1);
    final last = math.max(0, deck.length - 1).toDouble();
    var target = (row.value + rate * _rowFlingProjection).roundToDouble();
    if (speed.abs() >= _flickSpeed) {
      target = rate > 0
          ? math.max(target, row.value.floorToDouble() + 1)
          : math.min(target, row.value.ceilToDouble() - 1);
    }
    if (row.glideTime(target, rate) < _shortestGlide) target += rate.sign;
    if (target < 0 || target > last) {
      // Already past the end, the stretch springs back on its own.
      final outside = row.value < 0 || row.value > last;
      row.settle(
        target < 0 ? 0.0 : last,
        ShellSprings.recentsEdge,
        velocity: outside ? 0 : rate,
      );
    } else if (row.glideTime(target, rate) <= _longestGlide) {
      row.glide(target, rate);
    } else {
      row.settle(target, ShellSprings.appStrip, velocity: rate);
    }
  }

  double _nearestCard(double position) =>
      position.roundToDouble().clamp(0.0, math.max(0, widget.deck.length - 1));

  /// Past the first and last card the row stretches elastically.
  double _stretch(double position) {
    final deck = widget.deck;
    final last = math.max(0, deck.length - 1).toDouble();
    final edge = position.clamp(0.0, last).toDouble();
    final stride = deck.geometry.strideAt(1);
    final extent = deck.geometry.size.width;
    final past = (position - edge) * stride;
    if (past == 0 || stride <= 0 || extent <= 0) return edge;
    const resistance = 0.55;
    final stretch = 1 - 1 / (past.abs() * resistance / extent + 1);
    return edge + past.sign * stretch * extent / stride;
  }

  @override
  Widget build(BuildContext context) {
    if (!_presenting) return const SizedBox.shrink();
    final deck = widget.deck;
    final geometry = deck.geometry;
    final interactive = widget.recents;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !interactive,
        child: Listener(
          onPointerDown: _catchRow,
          onPointerUp: _releaseCatch,
          onPointerCancel: _releaseCatch,
          child: GestureDetector(
            onHorizontalDragStart: _startRowDrag,
            onHorizontalDragUpdate: _moveRow,
            onHorizontalDragEnd: _endRowDrag,
            onHorizontalDragCancel: () => _endRowDrag(null),
            child: ValueListenableBuilder<FrostedBackdrop?>(
              valueListenable:
                  widget.backdrop ??
                  const AlwaysStoppedAnimation<FrostedBackdrop?>(null),
              builder: (context, backdrop, stack) => WindowBackdropCache(
                backdrop: backdrop,
                motion: deck,
                overlayColor: OverviewScrim.colorOf(context),
                overlayOpacity: _open,
                child: stack!,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  OverviewScrim(
                    opacity: _openAnimation,
                    onTap: widget.onCloseRecents,
                  ),
                  if (deck.length == 0)
                    EmptyOverviewState(progress: _openAnimation),
                  if (widget.showSystemStats &&
                      !geometry.isEmpty &&
                      widget.selection == null)
                    _RecentsStatsDockSlot(
                      geometry: geometry,
                      fullyOpen: _recentsFullyOpen,
                      occluded: widget.statsOccluded,
                    ),
                  for (final id in _drawn)
                    if ((_windows[id], _poses[id]) case (
                      final window?,
                      final pose?,
                    ))
                      _DeckCard(
                        key: ValueKey<int>(id),
                        split: widget.split?.pair.anchor == id
                            ? widget.split
                            : null,
                        onMenu:
                            widget.onSplit != null &&
                                !window.isLocalFlutter &&
                                (widget.windowsOver[id]?.isEmpty ?? true)
                            ? () => setState(() => _menu = id)
                            : null,
                        window: window,
                        over: widget.windowsOver[id] ?? const <DenialWindow>[],
                        pose: pose,
                        labelWidth: geometry.card.width,
                        labelOpacity: _labelOpacity,
                        onOpen: widget.onOpenWindow,
                        onLeaving: widget.onLeaveWindow,
                        onDismissed: widget.onDismissWindow,
                        onMoveToDesk: widget.onMoveWindowToDesk,
                      ),
                  if (widget.selection case final chosen?)
                    SplitSelection(
                      window: chosen,
                      cancel: widget.onCancelSplit!,
                    ),
                  if ((_windows[_menu], _poses[_menu]) case (
                    final window?,
                    final pose?,
                  ))
                    SplitMenu(
                      card: pose.value.rect,
                      cancel: () => setState(() => _menu = null),
                      select: () {
                        setState(() => _menu = null);
                        widget.onSplit?.call(window);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

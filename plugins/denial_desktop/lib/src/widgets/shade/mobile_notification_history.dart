import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_desktop/src/state/notification_groups.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/gestures.dart' show Drag, DragStartDetails;
import 'package:flutter/rendering.dart' show ViewportOffset;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/controls.dart' show TrimmedEllipsisText;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/rendering.dart'
    show WindowBackdropCache, WindowBackdropMotion;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart' show ShellText;

import '../notification_banner.dart';
import '../notification_gaps.dart';
import '../notification_opening.dart';
import '../notification_rows.dart';
import '../mobile_ui_metrics.dart';
import 'notification_shade_list.dart';
import 'shade_backdrop_scene.dart';
import 'shade_dismiss_gesture.dart';
import 'shade_live_scope.dart';
import '../shell_closing.dart';

part 'mobile_notification_history_rows.dart';

/// A separate scrollable notification stack for the notification page.
/// Only a completed close rearms the staggered entrance, never a drag reversal.
class MobileNotificationHistory extends ConsumerStatefulWidget {
  const MobileNotificationHistory({
    required this.progress,
    required this.closed,
    this.active = true,
    this.live,
    super.key,
  });

  final Animation<double> progress;

  /// The shell is in its closed state (neither open nor actively dragging).
  /// The animation must also reach zero before the next entrance is armed.
  final bool closed;
  final bool active;

  /// True while the notification page is visible or animating. When false,
  /// the widget avoids watching live notification and media providers.
  /// Defaults to `active || !closed`.
  final bool? live;

  @override
  ConsumerState<MobileNotificationHistory> createState() =>
      _MobileNotificationHistoryState();
}

class _MobileNotificationHistoryState
    extends ConsumerState<MobileNotificationHistory>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  final ScrollController _scroll = ScrollController();
  final _rowMotion = NotificationMotion();
  late final _gaps = NotificationGaps(
    vsync: this,
    onChanged: () => setState(() => _rowsRevision++),
  );
  late final _openings = NotificationGroupOpenings(
    vsync: this,
    onChanged: () => setState(() => _rowsRevision++),
  );
  late final _sliding = NotificationSliding(
    opens: _slideOpens,
    closes: _slideCloses,
    past: _scrollOn,
  );
  int _rowsRevision = 0;
  Animation<double>? _motionProgress;
  Listenable? _motion;
  bool _armed = true;
  bool _reducedMotion = false;
  bool _acknowledgeScheduled = false;
  bool _scopeLive = true;
  Widget? _frozen;
  Object? _frozenKey;

  @override
  void initState() {
    super.initState();
    _entrance = MotionController(
      vsync: this,
      duration:
          Motion.notificationHistorySlide +
          Motion.notificationHistoryStagger *
              Motion.notificationHistoryMaxStagger,
    );
    widget.progress.addListener(_observeProgress);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scopeLive = ShadeLiveScope.of(context);
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) _entrance.value = 1;
    _observeProgress();
  }

  @override
  void didUpdateWidget(covariant MobileNotificationHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress) {
      oldWidget.progress.removeListener(_observeProgress);
      widget.progress.addListener(_observeProgress);
    }
    _observeProgress();
  }

  bool get _isLive =>
      (widget.live ?? (widget.active || !widget.closed)) && _scopeLive;

  void _observeProgress() {
    if (widget.closed && widget.progress.value <= 0) _armed = true;
    if (!_isLive) return;
    if (_armed && widget.progress.value > 0) {
      _armed = false;
      if (_reducedMotion) {
        _entrance.value = 1;
      } else {
        _entrance.forward(from: 0);
      }
    }
    _scheduleAcknowledgement();
  }

  void _scheduleAcknowledgement() {
    if (_acknowledgeScheduled || !widget.active || widget.progress.value <= 0) {
      return;
    }
    _acknowledgeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _acknowledgeScheduled = false;
      if (!mounted ||
          !widget.active ||
          widget.progress.value <= 0 ||
          ref.read(referenceShellProvider).lockLayerVisible) {
        return;
      }
      final state = ref.read(desktopNotificationsProvider);
      final controller = ref.read(desktopNotificationsProvider.notifier);
      // A notification already shown in the drawer must not pop up again
      // when the drawer closes. Its history and active actions remain intact.
      for (final id in state.bannerQueue) {
        controller.hideBanner(id);
      }
      if (widget.progress.value >= 1) controller.markAllRead();
    });
  }

  /// With more of the list above, a slide down brings that.
  bool _slideOpens() =>
      !_scroll.hasClients || _scroll.position.extentBefore < 1;

  /// With more of the card below, a slide up brings that.
  bool _slideCloses(RenderBox card) {
    if (!_scroll.hasClients) return true;
    final list =
        _scroll.position.context.storageContext.findRenderObject()!
            as RenderBox;
    final bottom = card.localToGlobal(
      Offset(0, card.size.height),
      ancestor: list,
    );
    return bottom.dy <= list.size.height + 1;
  }

  Drag? _scrollOn(DragStartDetails details) =>
      _scroll.hasClients && _scroll.position.extentAfter >= 1
      ? _scroll.position.drag(details, () {})
      : null;

  /// A finger let go of the group [key].
  void _settleGroup(
    String key,
    NotificationOpening opening,
    bool open,
    double velocity,
  ) {
    opening.settle(open: open, animate: !_reducedMotion, velocity: velocity);
    final groups = ref.read(expandedNotificationGroupsProvider.notifier);
    open ? groups.expand(key) : groups.collapse(key);
  }

  /// Everything that moves a card on screen without repainting it, for the
  /// cached glass slices: the shade, the entrance, scrolling, and row layout
  /// or dismissal. The same merge while the shade progress is unchanged.
  Listenable _motionFor(Animation<double> progress) {
    if (!identical(progress, _motionProgress)) {
      _motionProgress = progress;
      _motion = Listenable.merge([progress, _entrance, _scroll, _rowMotion]);
    }
    return _motion!;
  }

  @override
  Widget build(BuildContext context) {
    _scopeLive = ShadeLiveScope.of(context);
    if (!_isLive) {
      return _frozen ?? const SizedBox.shrink();
    }
    final state = ref.watch(desktopNotificationsProvider);
    final theme = context.shellTheme;
    final cachedGlass =
        theme.effectivePanelOpacity < 1 &&
        WindowBackdropCache.maybeOf(context) != null;
    final controller = ref.read(desktopNotificationsProvider.notifier);
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.lockLayerVisible),
    );
    final preview = locked ? state.lockPreview : NotificationPreviewMode.full;
    final expanded = ref.watch(expandedNotificationGroupsProvider);
    // A per-app group opens in place; Denial's stacked card opens into rows.
    final appGroups =
        MobileNotificationMetrics.of(context).grouping ==
        ShellNotificationGrouping.appGroup;
    ref.listen(expandedNotificationGroupsProvider, (before, after) {
      if (!appGroups) {
        _openings.follow(
          before ?? const {},
          after,
          stacks: (key) => ref
              .read(desktopNotificationsProvider)
              .groups
              .any((group) => group.key == key && group.stacked),
          // Before the shade shows, a group it is to show open simply is.
          animate: !_reducedMotion && !locked && widget.progress.value > 0,
        );
      }
      setState(() => _rowsRevision++);
    });
    // The playing media leads the list, as its own card.
    final media = ref.watch(
      mediaPlaybackProvider.select(
        (playback) => playback.value?.available ?? false,
      ),
    );
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final textDirection = Directionality.of(context);
    final metrics = MobileUiMetrics.of(context);
    final buildKey = (
      widget.progress,
      state.groups,
      preview,
      locked,
      expanded,
      media,
      cachedGlass,
      _rowsRevision,
      viewPadding,
      textDirection,
      theme,
      metrics.visual(1),
    );
    if (_frozen != null && _frozenKey == buildKey) {
      _scheduleAcknowledgement();
      return _frozen!;
    }
    final groups = preview == NotificationPreviewMode.hidden
        ? const <DesktopNotificationGroup>[]
        : state.groups;
    // Locked, groups stay folded and history only shows.
    final rows = notificationHistoryRows(
      groups,
      locked || appGroups ? const <String>{} : expanded,
      moving: locked || appGroups ? const [] : _openings.keys,
      // As many of the shortest cards as fill the screen.
      reach:
          MediaQuery.sizeOf(context).height ~/
          metrics.visual(
            MobileNotificationMetrics.of(context).leadingArtwork +
                MobileNotificationMetrics.of(context).verticalContentInset * 2,
          ),
    );
    final first = media ? 1 : 0;
    final items = _gaps.among(rows);
    final indices = <Object, int>{
      if (media) mediaPlayerOpenKey: 0,
      for (final (i, item) in items.indexed)
        if (item is NotificationHistoryRow) item.key: first + i,
    };
    _scheduleAcknowledgement();
    _frozenKey = buildKey;
    // A swipe the list has nothing more for moves the shade with the finger.
    return _frozen = WindowBackdropMotion(
      motion: _motionFor(widget.progress),
      child: _HistoryScrollView(
        progress: widget.progress,
        key: const PageStorageKey('mobile-notification-history'),
        controller: _scroll,
        physics: const _HistoryScrollPhysics(),
        primary: false,
        clipBehavior: Clip.none,
        slivers: [
          _HistoryWidth.list(
            context,
            NotificationShadeList(
              progress: widget.progress,
              entrance: _entrance,
              fadeExtent: metrics.visual(56),
              opaqueRows: cachedGlass,
              onRowsMoved: _rowMotion.moved,
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (media && index == 0) {
                    return _mediaRow(
                      cachedGlass: cachedGlass,
                      preview: preview,
                      locked: locked,
                    );
                  }
                  final itemIndex = index - first;
                  if (itemIndex == items.length) {
                    return _ColorOsNotificationReveal(
                      reveal: _revealOf(index),
                      index: index,
                      cachedGlass: cachedGlass,
                      child: const _HistoryClearRow(),
                    );
                  }
                  final item = items[itemIndex];
                  if (item is NotificationGap) {
                    return NotificationGapSpace(item);
                  }
                  final row = item as NotificationHistoryRow;
                  void leave(double height) =>
                      _gaps.open(rows.indexOf(row), height);
                  return _ColorOsNotificationReveal(
                    // The outermost, for the list to find it by; and a row that
                    // moves for a new one keeps what the user types.
                    key: ValueKey<Object>(row.key),
                    reveal: _revealOf(index),
                    index: index,
                    cachedGlass: cachedGlass,
                    child: switch (row) {
                      NotificationGroupHeaderRow(:final group) =>
                        _HistoryGroupHeader(
                          group: group,
                          opening: _openings[group.key],
                          hold: () => _openings.of(group.key, open: true),
                          onSettle: (opening, open, velocity) =>
                              _settleGroup(group.key, opening, open, velocity),
                          sliding: NotificationSliding(past: _scrollOn),
                          onCollapse: () => ref
                              .read(expandedNotificationGroupsProvider.notifier)
                              .collapse(group.key),
                          onClear: !locked && group.clearable
                              ? () => controller.dismissGroupFromHistory(
                                  group.key,
                                )
                              : null,
                        ),
                      NotificationGroupRow(:final group) when appGroups =>
                        _HistoryAppGroup(
                          group: group,
                          expanded: !locked && expanded.contains(group.key),
                          preview: preview,
                          interactive: !locked,
                          onDismissed: leave,
                        ),
                      NotificationGroupRow(:final group) =>
                        _HistoryNotification(
                          record: group.newest,
                          group: group,
                          groupOpening: _openings[group.key],
                          holdGroup: () => _openings.of(group.key, open: false),
                          onSettleGroup: (opening, open, velocity) =>
                              _settleGroup(group.key, opening, open, velocity),
                          sliding: _sliding,
                          preview: preview,
                          interactive: !locked,
                          onDismiss: () =>
                              controller.dismissGroupFromHistory(group.key),
                          // One that keeps what can't be cleared stays.
                          onDismissed: (height) {
                            if (!ref
                                .read(desktopNotificationsProvider)
                                .hasGroup(group.key)) {
                              leave(height);
                            }
                          },
                          onExpand: () => ref
                              .read(expandedNotificationGroupsProvider.notifier)
                              .expand(group.key),
                        ),
                      NotificationRow(:final record, :final group) =>
                        _HistoryNotification(
                          record: record,
                          group: identical(record, group?.newest)
                              ? group
                              : null,
                          folded: false,
                          groupOpening: group == null
                              ? null
                              : _openings[group.key],
                          sliding: _sliding,
                          preview: preview,
                          interactive: !locked,
                          onDismiss: () => controller.dismissFromHistory(
                            record.notification.id,
                          ),
                          onDismissed: leave,
                          onOpen: () {
                            if (openNotification(ref, record.notification.id)) {
                              ref
                                  .read(referenceShellProvider.notifier)
                                  .closeQuickSettings();
                            }
                          },
                          onAction: (key) => controller.invokeAction(
                            record.notification.id,
                            key,
                          ),
                        ),
                    },
                  );
                },
                childCount:
                    first + items.length + (rows.isNotEmpty && !locked ? 1 : 0),
                findChildIndexCallback: (key) =>
                    key is ValueKey && indices.containsKey(key.value)
                    ? indices[key.value]
                    : null,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: NotificationReplySpace()),
        ],
      ),
    );
  }

  /// The playing media's card, at the top of the list.
  Widget _mediaRow({
    required bool cachedGlass,
    required NotificationPreviewMode preview,
    required bool locked,
  }) {
    return _ColorOsNotificationReveal(
      reveal: _revealOf(0),
      index: 0,
      cachedGlass: cachedGlass,
      child: _HistoryMedia(
        key: const ValueKey<Object>(mediaPlayerOpenKey),
        showDetails: preview == NotificationPreviewMode.full,
        onOpen: locked
            ? null
            : (from) {
                openMediaPlayer(ref, from: from);
                ref.read(referenceShellProvider.notifier).closeQuickSettings();
              },
      ),
    );
  }

  /// Rows past the last stagger share one reveal.
  Animation<double> _revealOf(int index) {
    final stagger = index.clamp(0, Motion.notificationHistoryMaxStagger);
    return _reveals[stagger] ??= _entrance.drive(
      Animatable.fromCallback(
        (entrance) => _ColorOsNotificationReveal.revealAt(entrance, stagger),
      ),
    );
  }

  final _reveals = <int, Animation<double>>{};

  @override
  void dispose() {
    widget.progress.removeListener(_observeProgress);
    _entrance.dispose();
    _scroll.dispose();
    _rowMotion.dispose();
    _gaps.dispose();
    _openings.dispose();
    super.dispose();
  }
}

/// Separate notification rows reveal with alpha, scale, and negative vertical
/// spacing. This mirrors ColorOS' NotificationPanelSeparateAnimation instead
/// of treating the notification center as a horizontally sliding drawer.
class _ColorOsNotificationReveal extends StatelessWidget {
  const _ColorOsNotificationReveal({
    required this.reveal,
    required this.index,
    required this.cachedGlass,
    required this.child,
    super.key,
  });

  /// The row's eased reveal: [revealAt] its stagger.
  final Animation<double> reveal;
  final int index;

  /// Over cached glass the row fades through [NotificationReveal], without
  /// an opacity layer, and its text scales as an image.
  final bool cachedGlass;
  final Widget child;

  /// The row's eased reveal at [entrance], after its stagger.
  static double revealAt(double entrance, int index) {
    final staggerIndex = index.clamp(0, Motion.notificationHistoryMaxStagger);
    final duration = Motion.notificationHistorySlide.inMilliseconds;
    final stagger = Motion.notificationHistoryStagger.inMilliseconds;
    final total = duration + stagger * Motion.notificationHistoryMaxStagger;
    final phase = ((entrance * total - staggerIndex * stagger) / duration)
        .clamp(0.0, 1.0)
        .toDouble();
    return Motion.standard.transform(phase);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: reveal,
      child: NotificationShadeRow(reveal: reveal, child: child),
      builder: (context, child) {
        final staggerIndex = index.clamp(
          0,
          Motion.notificationHistoryMaxStagger,
        );
        final value = reveal.value;
        final initialScale = (0.85 - staggerIndex * 0.1)
            .clamp(0.0, 1.0)
            .toDouble();
        final baseSpacing = -30.0 * staggerIndex;
        final initialSpacing =
            baseSpacing - (1 - initialScale) * baseSpacing.abs();
        return Transform.translate(
          offset: Offset(0, initialSpacing * (1 - value)),
          child: Transform.scale(
            scale: initialScale + (1 - initialScale) * value,
            alignment: Alignment.topCenter,
            child: child,
          ),
        );
      },
    );
  }
}

/// The button that clears the list, under its last card.
class _HistoryClearRow extends StatelessWidget {
  const _HistoryClearRow();

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final metrics = MobileUiMetrics.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding.left +
            metrics.visual(
              MobileNotificationMetrics.of(context).horizontalMargin,
            ),
        0,
        padding.right +
            metrics.visual(
              MobileNotificationMetrics.of(context).horizontalMargin,
            ),
        metrics.visual(MobileNotificationMetrics.of(context).rowSpacing),
      ),
      child: Builder(
        builder: (context) => NotificationReveal.revealed(
          context,
          const Align(
            alignment: Alignment.centerRight,
            child: ClearNotificationHistoryButton(),
          ),
        ),
      ),
    );
  }
}

/// The list, with the shade's drag in front of its own.
class _HistoryScrollView extends CustomScrollView {
  const _HistoryScrollView({
    required this.progress,
    required ScrollController super.controller,
    super.physics,
    super.primary,
    super.clipBehavior,
    super.slivers,
    super.key,
  });

  final Animation<double> progress;

  @override
  Widget buildViewport(
    BuildContext context,
    ViewportOffset offset,
    AxisDirection axisDirection,
    List<Widget> slivers,
  ) => ShadeDismissGesture(
    progress: progress,
    canDrag: (distance) => shadeDragPastList(controller!, distance),
    child: super.buildViewport(context, offset, axisDirection, slivers),
  );
}

/// Avoid inheriting an always-scrollable platform physics for a short history.
/// The presence of a vertical scroll recognizer must match actual overflow.
class _HistoryScrollPhysics extends ClampingScrollPhysics {
  const _HistoryScrollPhysics({super.parent});

  @override
  _HistoryScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _HistoryScrollPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.maxScrollExtent > position.minScrollExtent;
}

import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_desktop/src/state/notification_groups.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';

import 'package:material_ui/material_ui.dart' show Icons;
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
    this.onScrolledChanged,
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

  /// Fires only when the list crosses between resting at the top (`<= 0.5`)
  /// and scrolled past the top (`> 0.5`).
  final ValueChanged<bool>? onScrolledChanged;

  @override
  ConsumerState<MobileNotificationHistory> createState() =>
      _MobileNotificationHistoryState();
}

class _MobileNotificationHistoryState
    extends ConsumerState<MobileNotificationHistory>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  final ScrollController _scroll = ScrollController();
  final _rowMotion = _RowMotion();
  late final _gaps = NotificationGaps(
    vsync: this,
    onChanged: () => setState(() {}),
  );
  Animation<double>? _motionProgress;
  Listenable? _motion;
  bool _armed = true;
  bool _reducedMotion = false;
  bool _acknowledgeScheduled = false;
  bool _scopeLive = true;
  bool _scrolled = false;
  Widget? _frozen;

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
    _scroll.addListener(_observeScroll);
    widget.progress.addListener(_observeProgress);
  }

  void _observeScroll() {
    final scrolled =
        _scroll.hasClients &&
        _scroll.position.hasPixels &&
        _scroll.offset > 0.5;
    if (scrolled == _scrolled) return;
    _scrolled = scrolled;
    widget.onScrolledChanged?.call(scrolled);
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
    final cachedGlass =
        context.shellTheme.effectivePanelOpacity < 1 &&
        WindowBackdropCache.maybeOf(context) != null;
    final controller = ref.read(desktopNotificationsProvider.notifier);
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.lockLayerVisible),
    );
    final preview = locked ? state.lockPreview : NotificationPreviewMode.full;
    final groups = preview == NotificationPreviewMode.hidden
        ? const <DesktopNotificationGroup>[]
        : state.groups;
    // Locked, groups stay folded and history only shows.
    final expanded = locked
        ? const <String>{}
        : ref.watch(expandedNotificationGroupsProvider);
    // A per-app group opens in place; Denial's stacked card opens into rows.
    final appGroups =
        MobileNotificationMetrics.of(context).grouping ==
        ShellNotificationGrouping.appGroup;
    final rows = notificationHistoryRows(
      groups,
      appGroups ? const <String>{} : expanded,
    );
    // The playing media leads the list, as its own card.
    final media = ref.watch(
      mediaPlaybackProvider.select(
        (playback) => playback.value?.available ?? false,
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
    // Clamping physics only installs a scroll drag recognizer when content
    // actually overflows. Otherwise the parent moves the shade with the finger.
    return _frozen = ShadeDismissGesture(
      progress: widget.progress,
      canDrag: () =>
          _scroll.hasClients &&
          _scroll.position.hasContentDimensions &&
          _scroll.position.maxScrollExtent <= _scroll.position.minScrollExtent,
      child: WindowBackdropMotion(
        motion: _motionFor(widget.progress),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _observeScroll();
            return false;
          },
          child: CustomScrollView(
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
                      final key = ValueKey<Object>(row.key);
                      return _ColorOsNotificationReveal(
                        // A row that moves for a new one keeps what the user types.
                        key: key,
                        reveal: _revealOf(index),
                        index: index,
                        cachedGlass: cachedGlass,
                        child: switch (row) {
                          NotificationGroupHeaderRow(:final group) =>
                            _HistoryGroupHeader(
                              key: key,
                              group: group,
                              onCollapse: () => ref
                                  .read(
                                    expandedNotificationGroupsProvider.notifier,
                                  )
                                  .collapse(group.key),
                              onClear: !locked && group.clearable
                                  ? () => controller.dismissGroupFromHistory(
                                      group.key,
                                    )
                                  : null,
                            ),
                          NotificationGroupRow(:final group) when appGroups =>
                            _HistoryAppGroup(
                              key: key,
                              group: group,
                              expanded: expanded.contains(group.key),
                              preview: preview,
                              interactive: !locked,
                              onDismissed: leave,
                            ),
                          NotificationGroupRow(:final group) =>
                            _HistoryNotification(
                              key: key,
                              record: group.newest,
                              group: group,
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
                                  .read(
                                    expandedNotificationGroupsProvider.notifier,
                                  )
                                  .expand(group.key),
                            ),
                          NotificationRow(:final record) =>
                            _HistoryNotification(
                              key: key,
                              record: record,
                              preview: preview,
                              interactive: !locked,
                              onDismiss: () => controller.dismissFromHistory(
                                record.notification.id,
                              ),
                              onDismissed: leave,
                              onOpen: () {
                                if (openNotification(
                                  ref,
                                  record.notification.id,
                                )) {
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
                        first +
                        items.length +
                        (rows.isNotEmpty && !locked ? 1 : 0),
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
        ),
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
    _scroll.removeListener(_observeScroll);
    _entrance.dispose();
    _scroll.dispose();
    _rowMotion.dispose();
    _gaps.dispose();
    super.dispose();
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

class _RowMotion extends ChangeNotifier {
  void moved() => notifyListeners();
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
      child: NotificationReveal(reveal: reveal, child: child),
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

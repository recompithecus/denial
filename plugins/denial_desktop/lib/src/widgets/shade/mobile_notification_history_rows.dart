part of 'mobile_notification_history.dart';

/// The playing media's card in the history: not dismissible, its controls
/// work locked too; a tap opens the player when [onOpen] is set.
class _HistoryMedia extends LiveGatedConsumerWidget {
  const _HistoryMedia({required this.showDetails, this.onOpen, super.key});

  final bool showDetails;
  final ValueChanged<Rect?>? onOpen;

  @override
  Widget buildLive(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(mediaPlaybackProvider).value;
    if (playback == null || !playback.available) {
      return const SizedBox.shrink();
    }
    final padding = MediaQuery.viewPaddingOf(context);
    final metrics = MobileUiMetrics.of(context);
    final radius = MobileUiMetrics.notificationCorners(context);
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
      child: NotificationShadeSurface(
        borderRadius: radius,
        child: ShadeBackdropRegion(
          borderRadius: radius,
          child: MobileMediaCard(
            playback: playback,
            showDetails: showDetails,
            groupedBackdrop: true,
            cachedBackdrop: true,
            onOpen: onOpen,
          ),
        ),
      ),
    );
  }
}

class _HistoryNotification extends StatelessWidget {
  const _HistoryNotification({
    required this.record,
    required this.preview,
    required this.interactive,
    required this.onDismiss,
    required this.onDismissed,
    this.onOpen,
    this.onAction,
    this.group,
    this.folded = true,
    this.groupOpening,
    this.onExpand,
    this.holdGroup,
    this.onSettleGroup,
    this.sliding,
  });

  final DesktopNotificationRecord record;
  final NotificationPreviewMode preview;
  final bool interactive;
  final bool Function() onDismiss;

  /// It has gone, and was this tall.
  final ValueChanged<double> onDismissed;
  final VoidCallback? onOpen;
  final ValueChanged<String>? onAction;

  /// The stacked group this row is the newest of; [folded], it stands for all
  /// of it, and a tap runs [onExpand].
  final DesktopNotificationGroup? group;
  final bool folded;

  /// While the group it is in is on its way open or closed.
  final NotificationOpening? groupOpening;
  final VoidCallback? onExpand;
  final NotificationOpening Function()? holdGroup;
  final void Function(NotificationOpening opening, bool open, double velocity)?
  onSettleGroup;
  final NotificationSliding? sliding;

  void _dismiss(BuildContext context) {
    final height = context.size!.height;
    if (onDismiss()) onDismissed(height);
  }

  @override
  Widget build(BuildContext context) {
    final notification = record.notification;
    final padding = MediaQuery.viewPaddingOf(context);
    final metrics = MobileUiMetrics.of(context);
    final clearable =
        interactive &&
        ((folded ? group?.clearable : null) ?? notification.clearable);
    final row = Padding(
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
      child: Dismissible(
        key: ValueKey(notification.id),
        direction: clearable
            ? MobileUiMetrics.notificationDismissDirection(context)
            : DismissDirection.none,
        onUpdate: (_) => NotificationShadeList.invalidateOcclusion(context),
        confirmDismiss: (_) async {
          // The controller removes the row only if the request succeeds.
          // Do not leave a dismissed widget in the tree on bridge failure.
          _dismiss(context);
          return false;
        },
        child: Semantics(
          onDismiss: clearable ? () => _dismiss(context) : null,
          child: MobileNotificationCard(
            notification: notification,
            interactive: interactive,
            groupedBackdrop: true,
            cachedBackdrop: true,
            previewMode: preview,
            group: group,
            folded: folded,
            groupOpening: groupOpening,
            onExpandGroup: onExpand,
            holdGroup: holdGroup,
            onSettleGroup: onSettleGroup,
            sliding: sliding,
            onDefaultAction: onOpen,
            onAction: onAction,
            onDismiss: clearable ? () => onDismiss() : null,
            surfaceBuilder: (context, card) {
              final radius = MobileUiMetrics.notificationCorners(context);
              return NotificationShadeSurface(
                borderRadius: radius,
                child: ShadeBackdropRegion(borderRadius: radius, child: card),
              );
            },
          ),
        ),
      ),
    );
    // The group's other cards come out from behind its first.
    return NotificationPart(
      id: notification.id,
      opening: group == null ? groupOpening : null,
      motion: NotificationPartMotion.emerge,
      open: row,
    );
  }
}

/// Above an opened group's members: its app and count, and a button that
/// folds it back into one card.
class _HistoryGroupHeader extends StatelessWidget {
  const _HistoryGroupHeader({
    required this.group,
    required this.opening,
    required this.sliding,
    required this.hold,
    required this.onSettle,
    required this.onCollapse,
    this.onClear,
  });

  final DesktopNotificationGroup group;

  /// While [group] is on its way open or closed.
  final NotificationOpening? opening;
  final NotificationSliding sliding;
  final NotificationOpening Function() hold;
  final void Function(NotificationOpening opening, bool open, double velocity)
  onSettle;
  final VoidCallback onCollapse;

  /// Clears the opened group in one tap, where the theme closes with
  /// words ([ShellClosingTokens.words]): "Clear all" before the fold.
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final metrics = MobileUiMetrics.of(context);
    final l10n = context.l10n;
    final appName = notificationAppName(group.newest.notification, l10n);
    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        padding.left +
            metrics.visual(
              MobileNotificationMetrics.of(context).horizontalMargin +
                  MobileNotificationMetrics.of(context).horizontalContentInset,
            ),
        0,
        padding.right +
            metrics.visual(
              MobileNotificationMetrics.of(context).horizontalMargin,
            ),
        0,
      ),
      child: Builder(
        builder: (context) => NotificationReveal.revealed(
          context,
          Row(
            children: [
              Expanded(
                child: TrimmedEllipsisText(
                  l10n.notificationGroupHeader(appName, group.members.length),
                  maxLines: 1,
                  style: ShellText.base.copyWith(
                    color: context.shellColors.textSecondary,
                    fontSize: MobileNotificationMetrics.of(context)
                        .groupHeaderFontSize,
                    fontWeight: MobileNotificationMetrics.of(context)
                        .groupHeaderWeight,
                    height: 1.2,
                  ),
                ),
              ),
              if (onClear != null && context.shellTokens.closing.words)
                ShellClosingWord(
                  text: l10n.notificationGroupClearAll,
                  hint: l10n.notificationGroupClearAllLabel(
                    group.members.length,
                    appName,
                  ),
                  scale: metrics.visual(1),
                  onPressed: onClear!,
                ),
              _HistoryButton(
                label: l10n.notificationGroupCollapse(appName),
                icon: Icons.expand_less_rounded,
                onPressed: onCollapse,
              ),
            ],
          ),
        ),
      ),
    );
    // Its first card uncovers it on the way down.
    return NotificationPart(
      id: 'group',
      opening: opening,
      open: NotificationSlide(
        sliding: sliding,
        isOpen: opening?.open ?? true,
        hold: hold,
        onSettle: onSettle,
        child: header,
      ),
    );
  }
}

class _HistoryButton extends StatelessWidget {
  const _HistoryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.removes = false,
  });

  /// Whether a tap deletes or removes something at once: then no theme draws
  /// the icon.
  final bool removes;

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final metrics = MobileUiMetrics.of(context);
    final glyph = metrics.visual(
      MobileNotificationMetrics.of(context).detailsIcon,
    );
    return Semantics(
      button: true,
      label: label,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox.square(
            dimension: metrics.visual(
              MobileNotificationMetrics.of(context).detailsExtent,
            ),
            child: removes
                ? ShellBuiltInIcon(
                    icon,
                    color: context.shellColors.textSecondary,
                    size: glyph,
                  )
                : ShellIcon(
                    icon,
                    color: context.shellColors.textSecondary,
                    size: glyph,
                  ),
          ),
        ),
      ),
    );
  }
}

class ClearNotificationHistoryButton extends LiveGatedConsumerWidget {
  const ClearNotificationHistoryButton({super.key});
  @override
  Widget buildLive(BuildContext context, WidgetRef ref) {
    final canClear = ref.watch(
      desktopNotificationsProvider.select(
        (s) => s.history.any((record) => record.notification.clearable),
      ),
    );
    final locked = ref.watch(
      referenceShellProvider.select((s) => s.lockLayerVisible),
    );
    if (!canClear || locked) return const SizedBox.shrink();
    return _HistoryButton(
      label: context.l10n.notificationsClearAll,
      icon: Icons.clear_all_rounded,
      removes: true,
      onPressed: ref.read(desktopNotificationsProvider.notifier).clearAll,
    );
  }
}

/// A per-app group in the history ([ShellNotificationGrouping.appGroup]):
/// its newest rows, or all of them once opened; the line that counts the
/// rest opens it, and its head folds it again.
class _HistoryAppGroup extends ConsumerWidget {
  const _HistoryAppGroup({
    required this.group,
    required this.expanded,
    required this.preview,
    required this.interactive,
    required this.onDismissed,
  });

  final DesktopNotificationGroup group;
  final bool expanded;
  final NotificationPreviewMode preview;
  final bool interactive;

  /// It has gone, and was this tall.
  final ValueChanged<double> onDismissed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final padding = MediaQuery.viewPaddingOf(context);
    final metrics = MobileUiMetrics.of(context);
    final tokens = MobileNotificationMetrics.of(context);
    final controller = ref.read(desktopNotificationsProvider.notifier);
    final groups = ref.read(expandedNotificationGroupsProvider.notifier);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding.left + metrics.visual(tokens.horizontalMargin),
        0,
        padding.right + metrics.visual(tokens.horizontalMargin),
        metrics.visual(tokens.rowSpacing),
      ),
      child: MobileNotificationAppGroup(
        group: group,
        maxRows: expanded ? null : tokens.groupRows,
        previewMode: preview,
        interactive: interactive,
        groupedBackdrop: true,
        cachedBackdrop: true,
        onDismissGroup: interactive && group.clearable
            ? () {
                final height = context.size!.height;
                controller.dismissGroupFromHistory(group.key);
                // One that keeps what can't be cleared stays.
                if (!ref
                    .read(desktopNotificationsProvider)
                    .hasGroup(group.key)) {
                  onDismissed(height);
                }
              }
            : null,
        onDismissRow: (record) =>
            controller.dismissFromHistory(record.notification.id),
        onOpenRow: (record) {
          if (openNotification(ref, record.notification.id)) {
            ref.read(referenceShellProvider.notifier).closeQuickSettings();
          }
        },
        onRowAction: (record, key) =>
            controller.invokeAction(record.notification.id, key),
        onMore: interactive ? () => groups.expand(group.key) : null,
        onHead: interactive && expanded
            ? () => groups.collapse(group.key)
            : null,
        surfaceBuilder: (context, card) {
          final radius = MobileUiMetrics.notificationCorners(context);
          return NotificationShadeSurface(
            borderRadius: radius,
            child: ShadeBackdropRegion(borderRadius: radius, child: card),
          );
        },
      ),
    );
  }
}

/// The history's widest ([ShellNotificationTokens.listMaxWidth]): a wider
/// screen centres the list.
abstract final class _HistoryWidth {
  static Widget list(BuildContext context, Widget sliver) {
    final tokens = MobileNotificationMetrics.of(context);
    if (!tokens.listMaxWidth.isFinite) return sliver;
    final metrics = MobileUiMetrics.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final widest =
        metrics.visual(tokens.listMaxWidth + 2 * tokens.horizontalMargin) +
        padding.horizontal;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final side = ((constraints.crossAxisExtent - widest) / 2)
            .clamp(0.0, double.infinity)
            .toDouble();
        return SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side),
          sliver: sliver,
        );
      },
    );
  }
}

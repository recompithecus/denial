part of 'notification_banner.dart';

/// One group's notifications on a phone, when the theme groups them per app
/// ([ShellNotificationGrouping.appGroup]): a head names the app once, with
/// how many it holds and a cross that clears them all; a row per
/// notification, newest first, with its own time and actions; and past
/// [maxRows], one line that counts the rest. A group of one is a card
/// ([MobileNotificationCard]), not this.
class MobileNotificationAppGroup extends StatelessWidget {
  const MobileNotificationAppGroup({
    required this.group,
    super.key,
    this.maxRows,
    this.previewMode = NotificationPreviewMode.full,
    this.interactive = true,
    this.groupedBackdrop = false,
    this.cachedBackdrop = false,
    this.fade,
    this.surfaceBuilder,
    this.onDismissGroup,
    this.onDismissRow,
    this.onOpenRow,
    this.onRowAction,
    this.onMore,
    this.onHead,
  });

  final DesktopNotificationGroup group;

  /// The most rows it shows; null shows them all.
  final int? maxRows;

  final NotificationPreviewMode previewMode;

  /// False draws the rows without their actions and taps, as the lock
  /// screen does: a tap there asks for the PIN.
  final bool interactive;
  final bool groupedBackdrop;
  final bool cachedBackdrop;
  final Animation<double>? fade;
  final Widget Function(BuildContext, Widget)? surfaceBuilder;

  /// The head's cross: clears the group.
  final VoidCallback? onDismissGroup;

  /// A row swiped away; true when it went.
  final bool Function(DesktopNotificationRecord record)? onDismissRow;
  final ValueChanged<DesktopNotificationRecord>? onOpenRow;
  final void Function(DesktopNotificationRecord record, String action)?
  onRowAction;

  /// The line that counts the rest, and the head, when tapped.
  final VoidCallback? onMore;
  final VoidCallback? onHead;

  /// The rows a group of [count] shows, and how many the last line counts.
  static ({int rows, int more}) rowsFor(int count, int? maxRows) {
    final rows = maxRows == null ? count : count.clamp(0, maxRows);
    return (rows: rows, more: count - rows);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final visual = MobileUiMetrics.of(context).visual;
    final l10n = context.l10n;
    final appName = notificationAppName(group.newest.notification, l10n);
    final (:rows, :more) = rowsFor(group.members.length, maxRows);
    final radius = MobileUiMetrics.notificationCorners(context);
    final line = Container(
      height: visual(1),
      margin: EdgeInsets.only(left: visual(tokens.groupRowInset)),
      color: ShellTheme.of(context).surface(ShellSurfaceTier.tier2),
    );
    final children = <Widget>[
      _AppGroupHead(
        group: group,
        appName: appName,
        onDismiss: onDismissGroup,
        onTap: onHead,
      ),
      for (var i = 0; i < rows; i++) ...[
        if (i > 0) line,
        _AppGroupRow(
          key: ValueKey(group.members[i].notification.id),
          record: group.members[i],
          first: i == 0,
          last: i == rows - 1 && more == 0,
          previewMode: previewMode,
          interactive: interactive,
          onDismiss: onDismissRow,
          onOpen: onOpenRow,
          onAction: onRowAction,
        ),
      ],
      if (more > 0) ...[
        line,
        _AppGroupMore(
          label: l10n.notificationGroupMore(more, appName),
          onTap: onMore,
        ),
      ],
    ];
    final surface = DecoratedBox(
      decoration: mobileCardDecoration(context, radius),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    final card = Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.notificationGroupHeader(appName, group.members.length),
      child: mobileCardGlass(
        context,
        surface: ClipRRect(borderRadius: radius, child: surface),
        radius: radius,
        cachedBackdrop: cachedBackdrop,
        groupedBackdrop: groupedBackdrop,
        fade: fade,
      ),
    );
    return surfaceBuilder?.call(context, card) ?? card;
  }
}

/// The app's icon, name and count, once for the group, and its cross.
class _AppGroupHead extends StatelessWidget {
  const _AppGroupHead({
    required this.group,
    required this.appName,
    this.onDismiss,
    this.onTap,
  });

  final DesktopNotificationGroup group;
  final String appName;
  final VoidCallback? onDismiss;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final visual = MobileUiMetrics.of(context).visual;
    // The name starts where the rows' words do.
    final gap = visual(
      tokens.groupRowInset - tokens.horizontalContentInset - tokens.groupIcon,
    );
    final style = ShellText.base.copyWith(
      color: context.shellColors.textTertiary,
      fontSize: tokens.groupHeaderFontSize,
      fontWeight: tokens.groupHeaderWeight,
      height: 1.3,
    );
    final onDismiss = this.onDismiss;
    // Where the theme closes with words, "Clear all" ends the head's line.
    final closing = context.shellTokens.closing;
    final word = closing.words && onDismiss != null
        ? ShellClosingWord(
            text: context.l10n.notificationGroupClearAll,
            hint: context.l10n.notificationGroupClearAllLabel(
              group.members.length,
              appName,
            ),
            scale: visual(1),
            onPressed: onDismiss,
          )
        : null;
    final head = ConstrainedBox(
      constraints: BoxConstraints(minHeight: visual(tokens.groupHeadExtent)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          visual(tokens.horizontalContentInset),
          visual(tokens.groupHeadTop),
          word != null
              ? visual(tokens.horizontalContentInset)
              : visual(tokens.dismissInset + tokens.dismissExtent),
          0,
        ),
        child: Row(
          children: [
            NotificationArtwork(
              notification: group.newest.notification,
              size: visual(tokens.groupIcon),
              preferContentImage: false,
            ),
            SizedBox(width: gap),
            // The name gives way first; the count and the word keep whole.
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: TrimmedEllipsisText(
                      appName,
                      maxLines: 1,
                      style: style,
                    ),
                  ),
                  SizedBox(width: gap),
                  Text(
                    '${group.members.length}',
                    style: style.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            if (word != null) ...[
              SizedBox(width: visual(closing.headGap)),
              word,
            ],
          ],
        ),
      ),
    );
    return Stack(
      children: [
        if (onTap == null)
          head
        else
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Semantics(
              button: true,
              label: context.l10n.notificationGroupCollapse(appName),
              child: head,
            ),
          ),
        if (onDismiss != null && word == null)
          Positioned(
            // The cross centres on the head's line.
            top: visual(
              (tokens.groupHeadTop + tokens.groupHeadExtent) / 2 -
                  tokens.dismissExtent / 2,
            ),
            right: visual(tokens.dismissInset),
            child: _NotificationIconButton(
              label: context.l10n.notificationDismiss,
              icon: Icons.close_rounded,
              removes: true,
              visualScale: visual(1),
              tertiary: true,
              onPressed: onDismiss,
            ),
          ),
      ],
    );
  }
}

/// One notification in a group: no icon and no cross, its own time, and
/// its actions. It swipes away on its own.
class _AppGroupRow extends StatelessWidget {
  const _AppGroupRow({
    required this.record,
    required this.first,
    required this.last,
    required this.previewMode,
    required this.interactive,
    super.key,
    this.onDismiss,
    this.onOpen,
    this.onAction,
  });

  final DesktopNotificationRecord record;
  final bool first;
  final bool last;
  final NotificationPreviewMode previewMode;
  final bool interactive;
  final bool Function(DesktopNotificationRecord record)? onDismiss;
  final ValueChanged<DesktopNotificationRecord>? onOpen;
  final void Function(DesktopNotificationRecord record, String action)?
  onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final visual = MobileUiMetrics.of(context).visual;
    final l10n = context.l10n;
    final notification = record.notification;
    final full = previewMode == NotificationPreviewMode.full;
    final messages = notification.messages;
    final body = !full
        ? ''
        : messages.isEmpty
        ? plainNotificationBody(notification.body)
        : notificationMessageLines(messages, l10n, 2);
    final summary = !full
        ? l10n.notificationNew
        : notification.summary.isEmpty
        ? l10n.notificationGeneric
        : notification.summary;
    final onAction = interactive && full ? this.onAction : null;
    final actions = [
      if (onAction != null)
        for (final action in notification.actions)
          if (action.key != 'default') action,
    ];
    Widget row = Padding(
      padding: EdgeInsets.fromLTRB(
        visual(tokens.groupRowInset),
        visual(first ? tokens.copySpacing : tokens.groupRowSpacing),
        visual(tokens.groupRowEndInset),
        visual(last ? tokens.verticalContentInset : tokens.groupRowSpacing),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NotificationBody(
            notification: notification,
            summary: summary,
            bodyOf: (_) => body,
            rewrites: false,
            part: (_, of, _) => of(NotificationLook.card)!,
            fullPreview: full,
            compact: false,
            mobile: true,
            meta: tokens.meta == ShellNotificationMeta.afterBody && full
                ? _NotificationMetaLine(notification: notification)
                : null,
          ),
          if (actions.isNotEmpty) ...[
            SizedBox(height: visual(tokens.sectionSpacing)),
            _NotificationActions(
              key: const ValueKey('actions'),
              notification: notification,
              mobile: true,
              onAction: (key) => onAction!(record, key),
              builder: (context, press) => _NotificationWordActions(
                actions: [
                  for (final action in actions)
                    (
                      label: action.label.isEmpty ? action.key : action.label,
                      onPressed: () => press(action.key),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    final onOpen = this.onOpen;
    if (interactive && onOpen != null && notification.opensApp && full) {
      row = Semantics(
        button: true,
        label: l10n.notificationOpen(summary),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onOpen(record),
          child: row,
        ),
      );
    }
    final onDismiss = this.onDismiss;
    if (!interactive || onDismiss == null || !notification.clearable) {
      return row;
    }
    return Dismissible(
      key: ValueKey(notification.id),
      direction: MobileUiMetrics.notificationDismissDirection(context),
      confirmDismiss: (_) async {
        // The controller drops the row when the request succeeds.
        onDismiss(record);
        return false;
      },
      child: Semantics(onDismiss: () => onDismiss(record), child: row),
    );
  }
}

/// "N more from App": the group's rest, past its last shown row.
class _AppGroupMore extends StatelessWidget {
  const _AppGroupMore({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final visual = MobileUiMetrics.of(context).visual;
    final text = Padding(
      padding: EdgeInsets.fromLTRB(
        visual(tokens.groupRowInset),
        visual(tokens.groupRowSpacing),
        visual(tokens.groupRowEndInset),
        visual(tokens.verticalContentInset),
      ),
      child: TrimmedEllipsisText(
        label,
        maxLines: 1,
        style: ShellText.base.copyWith(
          color: context.shellColors.textSecondary,
          fontSize: tokens.bodyFontSize,
          fontWeight: FontWeight.w400,
          height: tokens.bodyHeight,
        ),
      ),
    );
    final onTap = this.onTap;
    if (onTap == null) return text;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: text,
      ),
    );
  }
}

/// A card's app and time after its body ([ShellNotificationMeta.afterBody]),
/// in the third ink with even figures; the time alone when [app] is null.
class _NotificationMetaLine extends StatelessWidget {
  const _NotificationMetaLine({required this.notification, this.app});

  final DesktopNotification notification;
  final String? app;

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final visual = MobileUiMetrics.of(context).visual;
    final time = notification.timeMs > 0
        ? _notificationTime(
            context,
            DateTime.fromMillisecondsSinceEpoch(notification.timeMs),
          )
        : null;
    final app = this.app;
    if (app == null && time == null) return const SizedBox.shrink();
    final style = ShellText.base.copyWith(
      color: context.shellColors.textTertiary,
      fontSize: tokens.metaFontSize,
      fontWeight: tokens.metaWeight,
      height: 1.3,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        if (app != null)
          Flexible(child: TrimmedEllipsisText(app, maxLines: 1, style: style)),
        if (app != null && time != null)
          // The gap is the head's: the row inset less the icon and inset.
          SizedBox(
            width: visual(
              tokens.groupRowInset -
                  tokens.horizontalContentInset -
                  tokens.groupIcon,
            ),
          ),
        if (time != null) Text(time, maxLines: 1, style: style),
      ],
    );
  }
}

/// A card's actions as words with no fill
/// ([ShellNotificationActionStyle.words]), [ShellNotificationTokens.actionSpacing]
/// apart; each keeps its full touch height.
class _NotificationWordActions extends StatelessWidget {
  const _NotificationWordActions({required this.actions, this.trailing});

  final List<({String label, VoidCallback onPressed})> actions;

  /// After the actions, a quieter word: the card's "Clear" or "Hide".
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final visual = MobileUiMetrics.of(context).visual;
    return Wrap(
      spacing: visual(tokens.actionSpacing),
      children: [
        for (final action in actions)
          Semantics(
            container: true,
            button: true,
            label: action.label,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: action.onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: visual(tokens.actionMinimumWidth),
                  minHeight: visual(tokens.actionHeight),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: visual(tokens.actionHorizontalInset),
                  ),
                  child: Align(
                    widthFactor: 1,
                    heightFactor: 1,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      action.label,
                      maxLines: 1,
                      style: ShellText.base.copyWith(
                        color: context.shellColors.textPrimary,
                        fontSize: tokens.actionFontSize,
                        fontWeight: tokens.actionWeight,
                        height: 1.25,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ?trailing,
      ],
    );
  }
}

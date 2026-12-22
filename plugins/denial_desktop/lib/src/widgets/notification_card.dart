part of 'notification_banner.dart';

class NotificationCard extends StatelessWidget {
  const NotificationCard({
    required this.notification,
    super.key,
    this.previewMode = NotificationPreviewMode.full,
    this.announce = false,
    this.compact = false,
    this.mobile = false,
    this.groupedBackdrop = false,
    this.cachedBackdrop = false,
    this.expanded = false,
    this.showActions = true,
    this.group,
    this.onExpandGroup,
    this.onDismiss,
    this.onDefaultAction,
    this.onAction,
    this.fade,
    this.cornerControl,
    this.floating = false,
  });

  final DesktopNotification notification;
  final NotificationPreviewMode previewMode;
  final bool announce;
  final bool compact;
  final bool mobile;
  final bool groupedBackdrop;

  /// Draw the enclosing [WindowBackdropCache]'s frost as the glass instead
  /// of filtering the live scene, when one is in scope.
  final bool cachedBackdrop;

  final bool expanded;
  final bool showActions;

  /// The stacked group this card, its newest member, stands for: a header
  /// with app, count and time, and lines for the next members.
  final DesktopNotificationGroup? group;

  /// A tap on a stacked card shows the group's members instead of opening.
  final VoidCallback? onExpandGroup;

  final VoidCallback? onDismiss;
  final VoidCallback? onDefaultAction;
  final ValueChanged<String>? onAction;

  /// A phone card's own fade: its live glass and its content fade apart,
  /// so the glass keeps blurring the scene behind it. An enclosing
  /// snapshot or opacity group would leave the blur nothing to read.
  final Animation<double>? fade;

  /// A phone card's control in its bottom right corner, such as the
  /// details chevron; the copy keeps clear of it.
  final Widget? cornerControl;

  /// A phone's banner, over an app: the theme's banner fill and edge.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final mobileMetrics = MobileUiMetrics.of(context);
    final visual = mobileMetrics.visual;
    final l10n = context.l10n;
    final appName = notificationAppName(notification, l10n);
    final fullPreview = previewMode == NotificationPreviewMode.full;
    final summary = fullPreview
        ? (notification.summary.isEmpty
              ? l10n.notificationGeneric
              : notification.summary)
        : l10n.notificationNew;
    final messages = notification.messages;
    final body = !fullPreview
        ? ''
        : messages.isEmpty
        ? plainNotificationBody(notification.body)
        : notificationMessageLines(messages, l10n, expanded ? null : 2);
    final stack = group?.stacked ?? false ? group : null;
    var hasDefaultAction = false;
    final namedActions = <DesktopNotificationAction>[];
    if (fullPreview && stack == null) {
      for (final action in notification.actions) {
        if (action.key != 'default') namedActions.add(action);
      }
      hasDefaultAction = onDefaultAction != null && notification.opensApp;
    }
    final semanticLabel = body.isEmpty
        ? l10n.notificationSemantics(appName, summary)
        : l10n.notificationSemanticsWithBody(appName, summary, body);
    final banner = !compact && !mobile;

    final panelSurface = banner || mobile;
    final radius = mobile
        ? MobileUiMetrics.notificationCorners(context)
        : BorderRadius.circular(
            banner ? theme.panelRadius : theme.nestedPanelRadius,
          );
    final copy = _copy(
      context,
      stack: stack,
      summary: summary,
      body: body,
      appName: appName,
      fullPreview: fullPreview,
      namedActions: namedActions,
    );

    final tokens = MobileNotificationMetrics.of(context);
    // The words-lead card's cross sits in its top corner, over the inset.
    final topCross = mobile && tokens.dismissButton && onDismiss != null
        ? Positioned(
            top: visual(tokens.dismissInset),
            right: visual(tokens.dismissInset),
            child: _NotificationIconButton(
              label: l10n.notificationDismiss,
              icon: Icons.close_rounded,
              visualScale: visual(1),
              tertiary: true,
              onPressed: onDismiss!,
            ),
          )
        : null;
    final corner = mobile ? cornerControl : null;
    // The control's icon lines up with the copy's corner; its touch target
    // reaches past it toward the card's edges.
    final cornerOffset = visual(
      MobileNotificationMetrics.of(context).horizontalContentInset -
          (MobileNotificationMetrics.of(context).detailsExtent -
                  MobileNotificationMetrics.of(context).detailsIcon) /
              2,
    );
    final decoration = DecoratedBox(
      decoration: _surfaceDecoration(context, panelSurface, radius),
      child: Padding(
        padding: mobile
            ? mobileMetrics.visualInsets(
                left: MobileNotificationMetrics.of(context)
                    .horizontalContentInset,
                top: MobileNotificationMetrics.of(context).verticalContentInset,
                right: MobileNotificationMetrics.of(context)
                    .horizontalContentInset,
                bottom: MobileNotificationMetrics.of(context)
                    .verticalContentInset,
              )
            : EdgeInsets.fromLTRB(
                compact ? 12 : 14,
                compact ? 11 : 13,
                compact ? 10 : 12,
                compact ? 12 : 14,
              ),
        child: mobile ? _mobileRow(context, copy, fullPreview) : copy,
      ),
    );
    final surface = corner == null && topCross == null
        ? decoration
        : Stack(
            fit: StackFit.passthrough,
            children: [
              decoration,
              if (corner != null)
                Positioned(
                  right: cornerOffset,
                  bottom: cornerOffset,
                  child: corner,
                ),
              ?topCross,
            ],
          );

    final content = mobile
        ? mobileCardGlass(
            context,
            surface: surface,
            radius: radius,
            cachedBackdrop: cachedBackdrop,
            groupedBackdrop: groupedBackdrop,
            fade: fade,
          )
        : surface;

    final expandGroup = stack == null ? null : onExpandGroup;
    final activate = expandGroup ?? (hasDefaultAction ? onDefaultAction : null);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      role: announce
          ? notification.urgency == DesktopNotificationUrgency.critical
                ? .alert
                : .status
          : null,
      button: activate != null,
      expanded: stack == null ? null : false,
      label: semanticLabel,
      onTap: activate,
      onDismiss: onDismiss,
      child: activate != null
          ? _NotificationActivator(
              semanticLabel: stack == null
                  ? l10n.notificationOpen(summary)
                  : l10n.notificationGroupExpand(stack.members.length, appName),
              onActivate: activate,
              borderRadius: radius,
              child: content,
            )
          : content,
    );
  }

  /// The card's fill and edge: a panel's gradient for a banner or a phone's
  /// card, a card's fill in a list; no hairline on a phone's glass.
  BoxDecoration _surfaceDecoration(
    BuildContext context,
    bool panelSurface,
    BorderRadius radius,
  ) {
    if (mobile) {
      return mobileCardDecoration(context, radius, floating: floating);
    }
    final theme = ShellTheme.of(context);
    return BoxDecoration(
      color: panelSurface
          ? null
          : theme.cardColor(context.shellColors.surfaceContainerLow),
      // A phone's notifications are cards, wherever they show; in glass
      // their opacity is the panels' anyway.
      gradient: !panelSurface
          ? null
          : mobile
          ? theme.cardGradient(
              context.shellColors.panelBackground,
              context.shellColors.panelBackgroundBottom,
            )
          : theme.panelGradient(
              context.shellColors.panelBackground,
              context.shellColors.panelBackgroundBottom,
            ),
      borderRadius: radius,
      border:
          mobile &&
              (theme.transparencyMode == ShellTransparencyMode.glass ||
                  !MobileNotificationMetrics.of(context).outline)
          ? null
          : Border.all(
              color: panelSurface
                  ? context.shellColors.hairline
                  : context.shellColors.hairlineSoft,
            ),
    );
  }

  /// The title, body, a stack's next members, progress and actions.
  Widget _copy(
    BuildContext context, {
    required DesktopNotificationGroup? stack,
    required String summary,
    required String body,
    required String appName,
    required bool fullPreview,
    required List<DesktopNotificationAction> namedActions,
  }) {
    final l10n = context.l10n;
    final visual = MobileUiMetrics.of(context).visual;
    final tokens = MobileNotificationMetrics.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stack != null) ...[
          _NotificationGroupHeader(
            notification: notification,
            count: stack.members.length,
            mobile: mobile,
          ),
          SizedBox(
            height: mobile
                ? visual(MobileNotificationMetrics.of(context).copySpacing)
                : 4,
          ),
        ],
        _NotificationBody(
          notification: notification,
          summary: mobile && !fullPreview ? appName : summary,
          body: mobile && !fullPreview ? l10n.notificationNew : body,
          fullPreview: fullPreview,
          compact: compact,
          mobile: mobile,
          expanded: expanded,
          metaApp: mobile && stack == null ? appName : null,
          titleEnd: mobile && tokens.dismissButton && onDismiss != null
              ? visual(
                  tokens.dismissInset +
                      tokens.dismissExtent -
                      tokens.horizontalContentInset,
                )
              : 0,
        ),
        if (stack != null && fullPreview)
          for (final record in stack.members.skip(1).take(2))
            _NotificationGroupLine(
              notification: record.notification,
              mobile: mobile,
            ),
        if (fullPreview && notification.hasProgress) ...[
          SizedBox(
            height: mobile
                ? visual(MobileNotificationMetrics.of(context).sectionSpacing)
                : 11,
          ),
          _NotificationProgress(
            value: notification.progress,
            visualScale: mobile ? visual(1) : 1,
          ),
        ],
        if (showActions && namedActions.isNotEmpty && onAction != null) ...[
          SizedBox(
            height: mobile
                ? visual(MobileNotificationMetrics.of(context).sectionSpacing)
                : 11,
          ),
          if (mobile &&
              tokens.actionStyle == ShellNotificationActionStyle.words)
            _NotificationWordActions(
              actions: [
                for (final action in namedActions)
                  (
                    label: action.label.isEmpty ? action.key : action.label,
                    onPressed: () => onAction!(action.key),
                  ),
              ],
            )
          else
            SizedBox(
              height: mobile
                  ? visual(MobileNotificationMetrics.of(context).actionHeight)
                  : 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: namedActions.length,
                separatorBuilder: (_, _) => SizedBox(
                  width: mobile
                      ? visual(
                          MobileNotificationMetrics.of(context).actionSpacing,
                        )
                      : 7,
                ),
                itemBuilder: (context, index) {
                  final action = namedActions[index];
                  return _NotificationActionButton(
                    label: action.label.isEmpty ? action.key : action.label,
                    mobile: mobile,
                    fontSize: mobile
                        ? MobileNotificationMetrics.of(context).actionFontSize
                        : 12,
                    visualScale: mobile ? visual(1) : 1,
                    textColor: mobile ? context.shellColors.textPrimary : null,
                    onPressed: () => onAction!(action.key),
                  );
                },
              ),
            ),
        ],
      ],
    );
  }

  /// A phone card's artwork, copy and dismiss button, side by side.
  Widget _mobileRow(BuildContext context, Widget copy, bool fullPreview) {
    final visual = MobileUiMetrics.of(context).visual;
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NotificationArtwork(
          notification: notification,
          size: visual(MobileNotificationMetrics.of(context).leadingArtwork),
          preferContentImage: fullPreview,
        ),
        SizedBox(
          width: visual(MobileNotificationMetrics.of(context).leadingGap),
        ),
        Expanded(
          child: cornerControl == null
              ? copy
              : Padding(
                  padding: EdgeInsets.only(
                    right: visual(
                      MobileNotificationMetrics.of(context).detailsIcon +
                          MobileNotificationMetrics.of(context).copySpacing,
                    ),
                  ),
                  child: copy,
                ),
        ),
        if (onDismiss != null &&
            !MobileNotificationMetrics.of(context).dismissButton)
          _NotificationIconButton(
            label: l10n.notificationDismiss,
            icon: Icons.close_rounded,
            visualScale: visual(1),
            onPressed: onDismiss!,
          ),
      ],
    );
  }
}

/// A phone card's glass under [surface]: the enclosing
/// [WindowBackdropCache]'s frost when [cachedBackdrop] finds one, a live
/// blur otherwise. [fade] fades glass and content apart, as
/// [NotificationCard.fade] describes.
Widget mobileCardGlass(
  BuildContext context, {
  required Widget surface,
  required BorderRadius radius,
  bool cachedBackdrop = false,
  bool groupedBackdrop = false,
  Animation<double>? fade,
}) {
  final theme = ShellTheme.of(context);
  final cache = cachedBackdrop && theme.effectivePanelOpacity < 1.0
      ? WindowBackdropCache.maybeOf(context)
      : null;
  if (cache == null) {
    final reveal = NotificationReveal.maybeOf(context);
    final revealed = NotificationReveal.revealed(context, surface);
    return ShellBackdropBlur(
      grouped: groupedBackdrop,
      blur:
          !ShadeBackdropScene.sharesBlur(context) &&
          theme.effectivePanelOpacity < 1.0,
      separateChild: true,
      borderRadius: radius,
      opacity: fade,
      backdropOpacity: fade ?? reveal,
      child: revealed,
    );
  }
  // The shared frost replaces a live blur pass per card.
  final revealed = NotificationReveal.revealed(context, surface);
  return Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: WindowBackdropSlice(
          cache: cache,
          borderRadius: radius,
          glass: theme.windowGlassShading,
          opacity: fade ?? NotificationReveal.maybeOf(context),
          fadeOverlay: true,
        ),
      ),
      if (fade == null)
        revealed
      else
        FadeTransition(opacity: fade, child: revealed),
    ],
  );
}

/// A phone card's fill and edge, wherever it shows; in glass its opacity is
/// the panels' anyway and it needs no hairline. A [floating] card, a
/// banner over an app, takes the banner's fill and edge.
BoxDecoration mobileCardDecoration(
  BuildContext context,
  BorderRadius radius, {
  bool floating = false,
}) {
  final theme = ShellTheme.of(context);
  final tokens = MobileNotificationMetrics.of(context);
  final fill = floating ? tokens.bannerFill : tokens.fill;
  final outline = floating
      ? tokens.bannerOutline ?? tokens.outline
      : tokens.outline;
  return BoxDecoration(
    color: fill == ShellNotificationFill.tier1
        ? theme.surface(ShellSurfaceTier.tier1)
        : null,
    gradient: fill == ShellNotificationFill.tier1
        ? null
        : theme.cardGradient(
            context.shellColors.panelBackground,
            context.shellColors.panelBackgroundBottom,
          ),
    borderRadius: radius,
    border: theme.transparencyMode == ShellTransparencyMode.glass || !outline
        ? null
        : Border.all(color: context.shellColors.hairline),
  );
}

class _NotificationBody extends StatelessWidget {
  const _NotificationBody({
    required this.notification,
    required this.summary,
    required this.body,
    required this.fullPreview,
    required this.compact,
    this.mobile = false,
    this.expanded = false,
    this.metaApp,
    this.titleEnd = 0,
  });

  final DesktopNotification notification;
  final String summary;
  final String body;
  final bool fullPreview;
  final bool compact;
  final bool mobile;
  final bool expanded;

  /// The app a phone's card names after its body, when the theme puts its
  /// app and time there ([ShellNotificationMeta.afterBody]); null names the
  /// time only, as a group's row does.
  final String? metaApp;

  /// Room at the title's end for a cross over the card's corner.
  final double titleEnd;

  @override
  Widget build(BuildContext context) {
    final visual = MobileUiMetrics.of(context).visual;
    final tokens = MobileNotificationMetrics.of(context);
    final title = TrimmedEllipsisText(
      summary,
      maxLines: expanded ? null : (mobile ? 1 : 2),
      style: ShellText.cardTitle.copyWith(
        color: mobile ? context.shellColors.textPrimary : null,
        fontSize: mobile ? tokens.titleFontSize : (compact ? 13.5 : 14.5),
        fontWeight: mobile ? tokens.titleWeight : FontWeight.w600,
        height: mobile ? tokens.titleHeight : 1.2,
        letterSpacing: 0,
      ),
    );
    final meta =
        mobile && fullPreview && tokens.meta == ShellNotificationMeta.afterBody
        ? _NotificationMetaLine(notification: notification, app: metaApp)
        : null;
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titleEnd > 0)
          Padding(
            padding: EdgeInsets.only(right: titleEnd),
            child: title,
          )
        else
          title,
        if (body.isNotEmpty) ...[
          SizedBox(height: mobile ? visual(tokens.copySpacing) : 4),
          TrimmedEllipsisText(
            body,
            maxLines: expanded
                ? null
                : mobile
                ? tokens.bodyMaxLines
                : (compact ? 2 : 3),
            style: ShellText.base.copyWith(
              color: mobile && !tokens.bodySecondaryInk
                  ? context.shellColors.textPrimary
                  : context.shellColors.textSecondary,
              fontSize: mobile ? tokens.bodyFontSize : (compact ? 12 : 12.5),
              fontWeight: FontWeight.w400,
              height: mobile ? tokens.bodyHeight : 1.34,
            ),
          ),
        ],
        if (meta != null) ...[
          SizedBox(height: visual(tokens.copySpacing)),
          meta,
        ],
      ],
    );
    if (mobile) {
      return copy;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NotificationArtwork(
          notification: notification,
          size: compact ? 58 : 68,
          preferContentImage: fullPreview,
        ),
        const SizedBox(width: 11),
        Expanded(child: copy),
      ],
    );
  }
}

class _NotificationProgress extends StatelessWidget {
  const _NotificationProgress({required this.value, this.visualScale = 1});

  final int value;
  final double visualScale;

  @override
  Widget build(BuildContext context) {
    final normalized = value.clamp(0, 100).toInt();
    return Semantics(
      label: context.l10n.notificationProgress(normalized),
      value: context.l10n.settingsPercent(normalized),
      child: ClipRRect(
        borderRadius: context.shellTheme.borderRadius(2 * visualScale),
        child: SizedBox(
          height:
              MobileNotificationMetrics.of(context).progressHeight *
              visualScale,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: context.shellColors.surfaceContainerHighest),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: normalized / 100,
                child: ColoredBox(color: ShellTheme.of(context).accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A conversation's last [count] messages, one per line; all when null.
String notificationMessageLines(
  List<DesktopNotificationMessage> messages,
  AppLocalizations l10n, [
  int? count,
]) {
  final shown = count == null || messages.length <= count
      ? messages
      : messages.sublist(messages.length - count);
  return [
    for (final message in shown)
      message.sender.isEmpty
          ? message.text
          : l10n.notificationMessage(message.sender, message.text),
  ].join('\n');
}

/// App, count and time of the newest member, above a stacked group's card.
class _NotificationGroupHeader extends StatelessWidget {
  const _NotificationGroupHeader({
    required this.notification,
    required this.count,
    required this.mobile,
  });

  final DesktopNotification notification;
  final int count;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final header = l10n.notificationGroupHeader(
      notificationAppName(notification, l10n),
      count,
    );
    final time = notification.timeMs > 0
        ? _notificationTime(
            context,
            DateTime.fromMillisecondsSinceEpoch(notification.timeMs),
          )
        : null;
    return TrimmedEllipsisText(
      time == null ? header : '$header · $time',
      maxLines: 1,
      style: ShellText.base.copyWith(
        color: context.shellColors.textSecondary,
        fontSize: mobile
            ? MobileNotificationMetrics.of(context).groupHeaderFontSize
            : 11.5,
        fontWeight: mobile
            ? MobileNotificationMetrics.of(context).groupHeaderWeight
            : FontWeight.w600,
        height: 1.2,
      ),
    );
  }
}

String _notificationTime(BuildContext context, DateTime time) {
  final now = DateTime.now();
  final today =
      time.year == now.year && time.month == now.month && time.day == now.day;
  return today
      ? localizedTime(context, time)
      : localizedShortDate(context, time);
}

/// One more member of a stacked group, on a single line under the newest.
class _NotificationGroupLine extends StatelessWidget {
  const _NotificationGroupLine({
    required this.notification,
    required this.mobile,
  });

  final DesktopNotification notification;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final messages = notification.messages;
    final detail = messages.isEmpty
        ? plainNotificationBody(notification.body)
        : notificationMessageLines(messages, l10n, 1);
    final visual = MobileUiMetrics.of(context).visual;
    final fontSize = mobile
        ? MobileNotificationMetrics.of(context).bodyFontSize
        : 12.0;
    return Padding(
      padding: EdgeInsets.only(
        top: mobile
            ? visual(MobileNotificationMetrics.of(context).copySpacing)
            : 3,
      ),
      child: TrimmedEllipsisText.spans(
        [
          TrimmedEllipsisSpan(
            notification.summary.isEmpty
                ? l10n.notificationGeneric
                : notification.summary,
            style: TextStyle(
              fontWeight: mobile
                  ? MobileNotificationMetrics.of(context).groupLineSummaryWeight
                  : FontWeight.w600,
            ),
          ),
          if (detail.isNotEmpty)
            TrimmedEllipsisSpan('  ${detail.split('\n').first}'),
        ],
        maxLines: 1,
        style: ShellText.base.copyWith(
          color: context.shellColors.textSecondary,
          fontSize: fontSize,
          fontWeight: FontWeight.w400,
          height: 1.3,
        ),
      ),
    );
  }
}

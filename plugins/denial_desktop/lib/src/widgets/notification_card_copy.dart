part of 'notification_banner.dart';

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
      style: context.textRoles.cardTitle.copyWith(
        color: mobile ? context.shellColors.textPrimary : null,
        fontSize: mobile ? tokens.titleFontSize : (compact ? 13.5 : 14.5),
        fontWeight: mobile
            ? tokens.titleWeight
            : context.nameWeight(FontWeight.w600),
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
                child: ColoredBox(color: context.shellTheme.meter),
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
            : context.textWeight(FontWeight.w600),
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
                  : context.nameWeight(FontWeight.w600),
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

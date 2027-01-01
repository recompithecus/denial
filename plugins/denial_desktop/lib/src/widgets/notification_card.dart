part of 'notification_banner.dart';

/// How much a [NotificationCard] shows.
enum NotificationLook {
  /// The newest of a stacked group, for all of it.
  group,
  card,

  /// All of its text, and what it can do.
  details,
}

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
    this.look = NotificationLook.card,
    this.openLook,
    this.opening,
    this.group,
    this.onExpandGroup,
    this.onDismiss,
    this.onDefaultAction,
    this.onAction,
    this.fade,
    this.cornerControl,
    this.floating = false,
    this.onHide,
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

  final NotificationLook look;

  /// The one it has open, where [opening] moves it from [look].
  final NotificationLook? openLook;
  final NotificationOpening? opening;

  /// The stacked group this card, its newest member, stands for as
  /// [NotificationLook.group]: a header with app, count and time, and lines
  /// for the next members.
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

  /// A banner's "Hide", where the theme closes with words: it hides the
  /// banner and leaves the notification in the list.
  final VoidCallback? onHide;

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
    String bodyOf(NotificationLook look) => !fullPreview
        ? ''
        : messages.isEmpty
        ? plainNotificationBody(notification.body)
        : notificationMessageLines(
            messages,
            l10n,
            look == NotificationLook.details ? null : 2,
          );
    // What it is, or is becoming.
    final shown = opening?.open ?? false ? openLook ?? look : look;
    final body = bodyOf(shown);
    final stack = shown == NotificationLook.group ? group : null;
    var hasDefaultAction = false;
    final namedActions = <DesktopNotificationAction>[];
    if (fullPreview) {
      for (final action in notification.actions) {
        if (action.key != 'default') namedActions.add(action);
      }
      hasDefaultAction =
          stack == null && onDefaultAction != null && notification.opensApp;
    }
    final semanticLabel = body.isEmpty
        ? l10n.notificationSemantics(appName, summary)
        : l10n.notificationSemanticsWithBody(appName, summary, body);
    final banner = !compact && !mobile;

    final panelSurface = banner;
    final tokens = MobileNotificationMetrics.of(context);
    final words = mobile && context.shellTokens.closing.words;
    final crosses =
        mobile && tokens.dismissButton && !words && onDismiss != null;
    final radius = mobile
        ? MobileUiMetrics.notificationCorners(context)
        : BorderRadius.circular(
            banner ? theme.panelRadius : theme.nestedPanelRadius,
          );

    /// The part of the copy that [of] makes for each look, moving between two
    /// unless it is the [same] in both.
    Widget part(
      String id,
      Widget? Function(NotificationLook look) of, {
      bool same = false,
      NotificationPartMotion motion = NotificationPartMotion.fade,
    }) {
      final openLook = opening == null || same ? null : this.openLook;
      return NotificationPart(
        // It keeps what it shows through an update that adds one above it.
        key: ValueKey(id),
        id: id,
        opening: openLook == null ? null : opening,
        closed: of(look),
        open: openLook == null ? null : of(openLook),
        motion: motion,
      );
    }

    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (group case final group?)
          part(
            'header',
            (look) => look != NotificationLook.group
                ? null
                : Padding(
                    padding: EdgeInsets.only(
                      bottom: mobile
                          ? visual(
                              MobileNotificationMetrics.of(context).copySpacing,
                            )
                          : 4,
                    ),
                    child: _NotificationGroupHeader(
                      notification: notification,
                      count: group.members.length,
                      mobile: mobile,
                    ),
                  ),
          ),
        _NotificationBody(
          notification: notification,
          summary: mobile && !fullPreview ? appName : summary,
          bodyOf: mobile && !fullPreview ? (_) => l10n.notificationNew : bodyOf,
          fullPreview: fullPreview,
          compact: compact,
          mobile: mobile,
          // A conversation shows its last messages closed and all of them open.
          rewrites: messages.length > 2,
          part: (id, of, motion) => part(
            id,
            of,
            same:
                (look == NotificationLook.details) ==
                (openLook == NotificationLook.details),
            motion: motion,
          ),
          titleEnd: crosses
              ? visual(
                  tokens.dismissInset +
                      tokens.dismissExtent -
                      tokens.horizontalContentInset,
                )
              : 0,
          meta:
              mobile &&
                  fullPreview &&
                  tokens.meta == ShellNotificationMeta.afterBody
              ? part(
                  'meta',
                  (look) => _NotificationMetaLine(
                    notification: notification,
                    app: look == NotificationLook.group ? null : appName,
                  ),
                  same: _sameGroup,
                )
              : null,
        ),
        if (group case final group? when fullPreview)
          part(
            'lines',
            (look) => look != NotificationLook.group
                ? null
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final record in group.members.skip(1).take(2))
                        _NotificationGroupLine(
                          notification: record.notification,
                          mobile: mobile,
                        ),
                    ],
                  ),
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
        if (namedActions.isNotEmpty && onAction != null ||
            words && (onHide != null || onDismiss != null))
          part(
            'actions',
            (look) => _actionArea(context, look, namedActions, appName),
            same:
                _sameGroup &&
                _showsActions(context, look) ==
                    _showsActions(context, openLook ?? look),
            // Uncovered, not faded: their glass needs the scene behind it.
            // Words have none.
            motion: mobile && tokens.actionStyle == .words
                ? NotificationPartMotion.fade
                : NotificationPartMotion.grow,
          ),
      ],
    );

    // The words-lead card's cross sits in its top corner, over the inset.
    final topCross = crosses
        ? Positioned(
            top: visual(tokens.dismissInset),
            right: visual(tokens.dismissInset),
            child: _NotificationIconButton(
              label: l10n.notificationDismiss,
              icon: Icons.close_rounded,
              removes: true,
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
    // Over a line of word actions (and the word that clears the card) the
    // control centres on that line instead of on the copy's corner.
    final wordLine =
        mobile &&
        tokens.actionStyle == ShellNotificationActionStyle.words &&
        ((_showsActions(context, shown) &&
                namedActions.isNotEmpty &&
                onAction != null) ||
            (words && (onHide != null || onDismiss != null)));
    final cornerBottom = wordLine
        ? visual(
            tokens.verticalContentInset +
                (tokens.actionHeight - tokens.detailsExtent) / 2,
          )
        : cornerOffset;
    final decoration = DecoratedBox(
      decoration: mobile
          ? mobileCardDecoration(context, radius, floating: floating)
          : ShellSurfaceDecoration(
              color: panelSurface
                  ? null
                  : theme.cardColor(context.shellColors.surfaceContainerLow),
              gradient: panelSurface
                  ? theme.panelGradient(
                      context.shellColors.panelBackground,
                      context.shellColors.panelBackgroundBottom,
                    )
                  : null,
              borderRadius: radius,
              border: panelSurface
                  ? context.floatingBorder
                  : theme.flowBorder(),
              // A banner's shadow is cast by what clips it,
              // NotificationBannerView.
              boxShadow: panelSurface
                  ? null
                  : theme.flowShadow(ShellDensity.of(context)),
            ),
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
        child: mobile
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NotificationArtwork(
                    notification: notification,
                    size: visual(
                      MobileNotificationMetrics.of(context).leadingArtwork,
                    ),
                    preferContentImage: fullPreview,
                  ),
                  SizedBox(
                    width: visual(
                      MobileNotificationMetrics.of(context).leadingGap,
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: cornerControl == null
                            ? 0
                            : visual(
                                MobileNotificationMetrics.of(context)
                                        .detailsIcon +
                                    MobileNotificationMetrics.of(context)
                                        .copySpacing,
                              ),
                      ),
                      child: copy,
                    ),
                  ),
                  if (onDismiss != null && !tokens.dismissButton && !words)
                    _NotificationIconButton(
                      label: l10n.notificationDismiss,
                      icon: Icons.close_rounded,
                      removes: true,
                      visualScale: visual(1),
                      onPressed: onDismiss!,
                    ),
                ],
              )
            : copy,
      ),
    );
    final surface = mobile
        ? Stack(
            fit: StackFit.passthrough,
            children: [
              decoration,
              if (corner != null)
                Positioned(
                  right: cornerOffset,
                  bottom: cornerBottom,
                  child: corner,
                ),
              ?topCross,
            ],
          )
        : decoration;

    final content = mobile
        ? mobileCardGlass(
            context,
            surface: surface,
            floating: floating,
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
      // Also without anything to do: it may be on its way to having it.
      child: _NotificationActivator(
        semanticLabel: stack == null
            ? l10n.notificationOpen(summary)
            : l10n.notificationGroupExpand(stack.members.length, appName),
        onActivate: activate,
        borderRadius: radius,
        child: content,
      ),
    );
  }

  /// It stands for its group in both of its looks, or in neither.
  bool get _sameGroup =>
      (look == NotificationLook.group) ==
      ((openLook ?? look) == NotificationLook.group);

  bool _showsActions(BuildContext context, NotificationLook look) =>
      switch (look) {
        NotificationLook.group => false,
        NotificationLook.card =>
          !mobile ||
              notification.incomingCall ||
              notification.ringingAlarm ||
              MobileNotificationMetrics.of(context).actionsAlwaysShown,
        NotificationLook.details => true,
      };

  /// The app's actions, and the word that closes the card; null without any.
  Widget? _actionArea(
    BuildContext context,
    NotificationLook look,
    List<DesktopNotificationAction> namedActions,
    String appName,
  ) {
    final visual = MobileUiMetrics.of(context).visual;
    final tokens = MobileNotificationMetrics.of(context);
    final onAction = this.onAction;
    final named =
        namedActions.isNotEmpty &&
        onAction != null &&
        _showsActions(context, look);
    final closing = mobile && context.shellTokens.closing.words
        ? _closeWord(
            context,
            look == NotificationLook.group ? group : null,
            appName,
          )
        : null;
    if (!named && closing == null) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: mobile ? visual(tokens.sectionSpacing) : 11),
        if (mobile && tokens.actionStyle == ShellNotificationActionStyle.words)
          _actions(
            named: named,
            builder: (context, press) => _NotificationWordActions(
              actions: [
                if (named)
                  for (final action in namedActions)
                    (
                      label: action.label.isEmpty ? action.key : action.label,
                      onPressed: () => press(action.key),
                    ),
              ],
              trailing: closing,
            ),
          )
        else ...[
          if (named)
            _actions(
              named: named,
              builder: (context, press) =>
                  _filledActions(context, namedActions, press),
            ),
          if (closing != null)
            Align(alignment: AlignmentDirectional.centerStart, child: closing),
        ],
      ],
    );
  }

  /// The actions [builder] draws, or the reply field one of them opened. The
  /// key keeps the field through an update that adds a line above it.
  Widget _actions({
    required bool named,
    required Widget Function(BuildContext context, ValueChanged<String> press)
    builder,
  }) => _NotificationActions(
    key: const ValueKey('actions'),
    notification: notification,
    mobile: mobile,
    onAction: named ? onAction! : (_) {},
    builder: builder,
  );

  /// The word where the cross was ([ShellClosingTokens.words]): "Hide" on a
  /// banner, "Clear all" on a stacked group, "Clear" on a card.
  Widget? _closeWord(
    BuildContext context,
    DesktopNotificationGroup? stack,
    String appName,
  ) {
    final l10n = context.l10n;
    final scale = MobileUiMetrics.of(context).visual(1);
    final onHide = this.onHide;
    if (onHide != null) {
      return ShellClosingWord(
        text: l10n.notificationHide,
        hint: l10n.notificationHideLabel,
        scale: scale,
        start: true,
        onPressed: onHide,
      );
    }
    final onDismiss = this.onDismiss;
    if (onDismiss == null) return null;
    return ShellClosingWord(
      text: stack == null
          ? l10n.notificationClear
          : l10n.notificationGroupClearAll,
      hint: stack == null
          ? l10n.notificationDismiss
          : l10n.notificationGroupClearAllLabel(stack.members.length, appName),
      scale: scale,
      start: true,
      onPressed: onDismiss,
    );
  }

  /// The app's actions as filled buttons in one scrolling row.
  Widget _filledActions(
    BuildContext context,
    List<DesktopNotificationAction> namedActions,
    ValueChanged<String> press,
  ) {
    final visual = MobileUiMetrics.of(context).visual;
    return SizedBox(
      height: _NotificationActionsMetrics.height(context, mobile: mobile),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: namedActions.length,
        separatorBuilder: (_, _) => SizedBox(
          width: mobile
              ? visual(MobileNotificationMetrics.of(context).actionSpacing)
              : 7,
        ),
        itemBuilder: (context, index) {
          final action = namedActions[index];
          return _NotificationActionButton(
            label: action.label.isEmpty ? action.key : action.label,
            mobile: mobile,
            fontSize: _NotificationActionsMetrics.fontSize(
              context,
              mobile: mobile,
            ),
            visualScale: mobile ? visual(1) : 1,
            textColor: mobile ? context.shellColors.textPrimary : null,
            onPressed: () => press(action.key),
          );
        },
      ),
    );
  }
}

/// The phone cards in it have no background of their own, neither glass nor
/// fill: they are on something that has one.
class BareMobileCards extends InheritedWidget {
  const BareMobileCards({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BareMobileCards>() != null;

  @override
  bool updateShouldNotify(BareMobileCards oldWidget) => false;
}

/// A phone card's glass under [surface]: the enclosing
/// [WindowBackdropCache]'s frost when [cachedBackdrop] finds one, a live
/// blur otherwise. [fade] fades glass and content apart, as
/// [NotificationCard.fade] describes. The theme's shadow
/// lies outside it, for the glass clips [surface] to its shape.
Widget mobileCardGlass(
  BuildContext context, {
  required Widget surface,
  required BorderRadius radius,
  bool floating = false,
  bool cachedBackdrop = false,
  bool groupedBackdrop = false,
  Animation<double>? fade,
}) => ShellFloating(
  borderRadius: radius,
  inFlow: !floating,
  opacity:
      fade ?? NotificationReveal.maybeOf(context) ?? kAlwaysCompleteAnimation,
  child: _cardGlass(
    context,
    surface: surface,
    radius: radius,
    cachedBackdrop: cachedBackdrop,
    groupedBackdrop: groupedBackdrop,
    fade: fade,
  ),
);

Widget _cardGlass(
  BuildContext context, {
  required Widget surface,
  required BorderRadius radius,
  required bool cachedBackdrop,
  required bool groupedBackdrop,
  required Animation<double>? fade,
}) {
  if (BareMobileCards.of(context)) return surface;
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
  if (BareMobileCards.of(context)) return const BoxDecoration();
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
        : floating
        ? context.floatingBorder
        : context.shellTheme.flowBorder(own: context.shellColors.hairline),
  );
}

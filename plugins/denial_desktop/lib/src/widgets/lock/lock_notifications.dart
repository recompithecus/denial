part of 'lock_screen_layer.dart';

/// The playing media and the phone's notifications under the clock, newest
/// first; those that do not fit scroll. Settings that hide notification
/// content leave the media card with its player's name and controls only. They
/// slide with the face and let other drags through to the swipe; a tap asks
/// for the PIN, then opens. The media card's controls work while locked.
class _LockNotifications extends ConsumerStatefulWidget {
  const _LockNotifications({
    required this.face,
    required this.scroll,
    required this.fade,
    required this.onOpen,
  });

  /// Where they go: [_MobileFace.notifications].
  final _MobileFace face;

  /// At rest it shows the card next to the clock.
  final ScrollController scroll;

  /// Out as the always-on picture comes, back as the screen lights.
  final Animation<double> fade;

  /// The tapped group's key, or [mediaPlayerOpenKey].
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<_LockNotifications> createState() => _LockNotificationsState();
}

class _LockNotificationsState extends ConsumerState<_LockNotifications>
    with TickerProviderStateMixin {
  static const double _clockGap = 24;

  late final _gaps = NotificationGaps(
    vsync: this,
    onChanged: () => setState(() {}),
  );

  /// Another card coming or going moves them, as a swipe aside does.
  final _motion = NotificationMotion();

  @override
  void dispose() {
    _gaps.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _LockNotifications(:face, :scroll, :fade, :onOpen) = widget;
    final state = ref.watch(desktopNotificationsProvider);
    final notifications = ref.read(desktopNotificationsProvider.notifier);
    final hidden = state.lockPreview == NotificationPreviewMode.hidden;
    final media = ref.watch(
      mediaPlaybackProvider.select(
        (playback) => playback.value?.available ?? false,
      ),
    );
    // The shade's history: a notification stays after its popup is gone.
    // A stacked group is one card with its app and count.
    final limit = context.shellTokens.lock.notesGroups;
    final groups = hidden
        ? const <DesktopNotificationGroup>[]
        : limit == null
        ? state.groups
        : state.groups.take(limit).toList(growable: false);
    if (groups.isEmpty && !media) {
      return const SizedBox.shrink();
    }
    final metrics = MobileUiMetrics.of(context);
    final look = context.shellTokens.lock;
    final cards = look.cards;
    // The cards below take [cards] from the scope; their spacing here too.
    final tokens = cards ?? MobileNotificationMetrics.of(context);
    final (rect, above) = face.notifications(
      MediaQuery.sizeOf(context),
      gap: metrics.visual(_clockGap),
      padding: MediaQuery.viewPaddingOf(context),
      look: look,
      cardMargin: metrics.visual(tokens.horizontalMargin),
    );
    final margin = metrics.visual(tokens.horizontalMargin);
    // The media card sits next to the clock.
    final first = media ? 1 : 0;
    final items = _gaps.among(groups);
    final indices = <Object, int>{
      if (media) mediaPlayerOpenKey: 0,
      for (final (i, item) in items.indexed)
        if (item is DesktopNotificationGroup) item.key: first + i,
    };
    // The cards leave in the gap to the clock, and in as much at the far end.
    final room = metrics.visual(_clockGap);
    final place = Rect.fromLTRB(
      rect.left,
      rect.top - room,
      rect.right,
      rect.bottom + room,
    );
    // Over the whole screen, for a fast finger is first seen past the card it
    // went down on.
    final Widget list = RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _LockCardsDragRecognizer:
            GestureRecognizerFactoryWithHandlers<_LockCardsDragRecognizer>(
              () => _LockCardsDragRecognizer(scroll),
              (recognizer) => recognizer
                ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                ..cards = Rect.fromLTRB(
                  place.left + margin,
                  place.top,
                  place.right - margin,
                  // The swipe pill's own strip is the face's.
                  math.min(
                    place.bottom,
                    MediaQuery.sizeOf(context).height -
                        ReferenceShellMetrics.gestureHitHeight -
                        ReferenceShellMetrics.gestureBottomInset,
                  ),
                ),
            ),
      },
      // A scrollbar's thumb would take the swipe to the PIN.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: WindowBackdropMotion(
          motion: _motion,
          child: LockCardList(
            controller: scroll,
            place: place,
            room: room,
            onCardsMoved: _motion.moved,
            // The recognizer drives it.
            physics: const NeverScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            // Above the clock, the first card sits next to it too.
            reverse: above,
            delegate: SliverChildBuilderDelegate(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: false,
              addSemanticIndexes: false,
              childCount: first + items.length,
              findChildIndexCallback: (key) =>
                  key is ValueKey ? indices[key.value] : null,
              (context, index) {
                if (index < first) {
                  return LockCard(
                    key: const ValueKey<Object>(mediaPlayerOpenKey),
                    builder: (context, shown) => _LockMediaCard(
                      showDetails: !hidden,
                      fade: AnimationMin(fade, shown),
                      onOpen: () => onOpen(mediaPlayerOpenKey),
                    ),
                  );
                }
                final item = items[index - first];
                if (item is NotificationGap) {
                  return NotificationGapSpace(item);
                }
                final group = item as DesktopNotificationGroup;
                void leave(BuildContext context) {
                  // The controller drops the rows when it can.
                  final height = context.size!.height;
                  notifications.dismissGroupFromHistory(group.key);
                  if (!ref
                      .read(desktopNotificationsProvider)
                      .hasGroup(group.key)) {
                    _gaps.open(groups.indexOf(group), height);
                  }
                }

                return LockCard(
                  key: ValueKey<Object>(group.key),
                  builder: (context, shown) => Padding(
                    padding: EdgeInsets.fromLTRB(
                      margin,
                      0,
                      margin,
                      metrics.visual(tokens.rowSpacing),
                    ),
                    // Swiped aside, it leaves the history; a swipe up still
                    // opens the phone.
                    child: Dismissible(
                      key: ValueKey(group.key),
                      direction: group.clearable
                          ? MobileUiMetrics.notificationDismissDirection(
                              context,
                            )
                          : DismissDirection.none,
                      onUpdate: (_) => _motion.moved(),
                      confirmDismiss: (_) async {
                        leave(context);
                        return false;
                      },
                      child: _LockNotificationPress(
                        onTap: () {
                          ref.read(hapticsServiceProvider).pulse();
                          onOpen(group.key);
                        },
                        child: _card(
                          group,
                          tokens,
                          state.lockPreview,
                          AnimationMin(fade, shown),
                          () => leave(context),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    return Positioned.fill(
      child: cards == null
          ? list
          : NotificationTokensScope(tokens: cards, child: list),
    );
  }

  /// A group as the theme shows it locked: Denial's stacked card, or a
  /// per-app group with its newest [ShellNotificationTokens.lockGroupRows]
  /// and a line for the rest. Its cross, where the theme draws one, clears
  /// it as a swipe does.
  Widget _card(
    DesktopNotificationGroup group,
    ShellNotificationTokens tokens,
    NotificationPreviewMode preview,
    Animation<double> fade,
    VoidCallback dismiss,
  ) {
    final onDismiss = group.clearable ? dismiss : null;
    if (group.stacked &&
        tokens.grouping == ShellNotificationGrouping.appGroup) {
      return MobileNotificationAppGroup(
        group: group,
        maxRows: tokens.lockGroupRows,
        interactive: false,
        previewMode: preview,
        groupedBackdrop: true,
        cachedBackdrop: true,
        fade: fade,
        onDismissGroup: onDismiss,
      );
    }
    return MobileNotificationCard(
      notification: group.newest.notification,
      group: group,
      interactive: false,
      previewMode: preview,
      groupedBackdrop: true,
      cachedBackdrop: true,
      fade: fade,
      onDismiss: onDismiss,
    );
  }
}

/// Scrolls the lock screen's cards. It takes a drag only while there is more to
/// show that way: any other drag is the face's, and opens the PIN. One it took
/// stays a scroll to its end.
class _LockCardsDragRecognizer extends VerticalDragGestureRecognizer {
  _LockCardsDragRecognizer(this._scroll) {
    onDown = (_) => _hold = _scroll.position.hold(() => _hold = null);
    onStart = (details) =>
        _drag = _scroll.position.drag(details, () => _drag = null);
    onUpdate = (details) => _drag?.update(details);
    onEnd = (details) => _drag?.end(details);
    onCancel = () {
      _hold?.cancel();
      _drag?.cancel();
    };
  }

  final ScrollController _scroll;
  ScrollHoldController? _hold;
  Drag? _drag;

  /// Where a finger has to go down for the cards to scroll: from anywhere
  /// else, or from nobody knows where, the drag is the face's.
  Rect cards = Rect.zero;

  @override
  bool isPointerAllowed(PointerEvent event) {
    if (event is! PointerDownEvent || _scroll.position.maxScrollExtent <= 0.0) {
      return false;
    }
    final down = TouchOrigins.localOf(event);
    return down != null &&
        cards.contains(down) &&
        super.isPointerAllowed(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final position = _scroll.position;
    final forward = axisDirectionIsReversed(position.axisDirection)
        ? globalDistanceMoved > 0.0
        : globalDistanceMoved < 0.0;
    // Less than a pixel left is the end.
    return (forward ? position.extentAfter : position.extentBefore) >= 1.0 &&
        super.hasSufficientGlobalDistanceToAccept(
          pointerDeviceKind,
          deviceTouchSlop,
        );
  }
}

/// The playing media on the lock screen. Its own controls take their taps
/// first; a tap anywhere else asks for the PIN, then opens the player.
class _LockMediaCard extends ConsumerWidget {
  const _LockMediaCard({
    required this.showDetails,
    required this.fade,
    required this.onOpen,
  });

  final bool showDetails;
  final Animation<double> fade;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(mediaPlaybackProvider).value;
    if (playback == null || !playback.available) {
      return const SizedBox.shrink();
    }
    final metrics = MobileUiMetrics.of(context);
    return Padding(
      key: const ValueKey(mediaPlayerOpenKey),
      padding: EdgeInsets.fromLTRB(
        metrics.visual(MobileNotificationMetrics.of(context).horizontalMargin),
        0,
        metrics.visual(MobileNotificationMetrics.of(context).horizontalMargin),
        metrics.visual(MobileNotificationMetrics.of(context).rowSpacing),
      ),
      child: _LockNotificationPress(
        onTap: () {
          ref.read(hapticsServiceProvider).pulse();
          onOpen();
        },
        child: MobileMediaCard(
          playback: playback,
          showDetails: showDetails,
          groupedBackdrop: true,
          cachedBackdrop: true,
          fade: fade,
        ),
      ),
    );
  }
}

/// The card gives under the finger and springs back as the face leaves for
/// the PIN.
class _LockNotificationPress extends StatefulWidget {
  const _LockNotificationPress({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_LockNotificationPress> createState() => _LockNotificationPressState();
}

class _LockNotificationPressState extends State<_LockNotificationPress>
    with SingleTickerProviderStateMixin {
  static const double _pressedScale = 0.95;

  late final AnimationController _press = MotionController(
    vsync: this,
    duration: Motion.scaled(const Duration(milliseconds: 90)),
    reverseDuration: Motion.scaled(const Duration(milliseconds: 380)),
  );

  // The release overshoots a little past full size before settling.
  late final Animation<double> _scale = CurvedAnimation(
    parent: _press,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeInBack,
  ).drive(Tween<double>(begin: 1.0, end: _pressedScale));

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  // A quick tap releases after the press finishes, when the card may
  // already be gone with the lock screen.
  void _release() {
    if (mounted) _press.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      onTap: widget.onTap,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _LiftTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<_LiftTapGestureRecognizer>(
                _LiftTapGestureRecognizer.new,
                (recognizer) => recognizer
                  ..onTapDown = ((_) => _press.forward())
                  ..onTapCancel = _release
                  ..onTap = () {
                    // A quick tap still shows the press before the release.
                    _press.forward().whenCompleteOrCancel(_release);
                    widget.onTap();
                  },
              ),
        },
        child: ScaleTransition(
          scale: _scale,
          child: WindowBackdropMotion(motion: _scale, child: widget.child),
        ),
      ),
    );
  }
}

/// Takes the tap as the finger lifts instead of waiting out the face's
/// double tap, so the PIN comes up at once.
class _LiftTapGestureRecognizer extends TapGestureRecognizer {
  @override
  void handlePrimaryPointer(PointerEvent event) {
    super.handlePrimaryPointer(event);
    if (event is PointerUpEvent) resolve(GestureDisposition.accepted);
  }
}

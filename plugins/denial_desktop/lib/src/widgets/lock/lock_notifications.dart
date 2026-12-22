part of 'lock_screen_layer.dart';

/// The playing media and the phone's notifications under the clock, as many
/// as fit, newest first. Settings that hide notification content leave the
/// media card with its player's name and controls only. They slide with the
/// face; a drag on them scrolls them while they have more to show that way
/// ([_LockNotesDrag]), and any other goes through to the swipe. A tap asks
/// for the PIN, then opens. The media card's controls work while locked.
class _LockNotifications extends ConsumerWidget {
  const _LockNotifications({
    required this.face,
    required this.drag,
    required this.fade,
    required this.onOpen,
  });

  /// Where they go: [_MobileFace.notifications].
  final _MobileFace face;

  /// The drags that scroll them, from the face's pan.
  final _LockNotesDrag drag;

  /// Out as the always-on picture comes, back as the screen lights.
  final Animation<double> fade;

  /// The tapped group's key, or [mediaPlayerOpenKey].
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(desktopNotificationsProvider);
    final hidden = state.lockPreview == NotificationPreviewMode.hidden;
    final media = ref.watch(
      mediaPlaybackProvider.select(
        (playback) => playback.value?.available ?? false,
      ),
    );
    // The shade's history: a notification stays after its popup is gone.
    // A stacked group is one card with its app and count.
    final groups = hidden
        ? const <DesktopNotificationGroup>[]
        : _newest(state.groups, context.shellTokens.lock.notesGroups);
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
      gap: metrics.visual(24),
      padding: MediaQuery.viewPaddingOf(context),
      look: look,
      cardMargin: metrics.visual(tokens.horizontalMargin),
    );
    // From the clock outward: the media card next to it, then the groups,
    // newest first. Built as they scroll in: with no limit on the groups
    // (ShellLockTokens.notesGroups) the list can be long.
    final items = <Widget Function()>[
      if (media)
        () => _LockMediaCard(
          showDetails: !hidden,
          fade: fade,
          onOpen: () => onOpen(mediaPlayerOpenKey),
        ),
      for (final group in groups)
        () => _row(context, ref, group, tokens, state.lockPreview),
    ];
    Widget list = ClipRect(
      key: drag.viewport,
      child: BackdropGroup(
        child: ListView.builder(
          controller: drag.controller,
          physics: const _LockNotesPhysics(),
          padding: EdgeInsets.zero,
          // Above the clock, the newest card sits next to it.
          reverse: above,
          itemCount: items.length,
          itemBuilder: (context, index) => items[index](),
        ),
      ),
    );
    // The last card fades out at the list's foot instead of being cut,
    // while there is more under it; scrolled to its end, it shows whole.
    if (look.notesFade > 0 && !above && rect.height > 0) {
      final hold = ((rect.height - look.notesFade) / rect.height)
          .clamp(0.0, 1.0)
          .toDouble();
      final controller = drag.controller;
      list = ListenableBuilder(
        listenable: controller,
        child: list,
        builder: (context, list) {
          final position = controller.hasClients ? controller.position : null;
          final more = position == null || !position.hasContentDimensions
              ? 1.0
              : (position.extentAfter / look.notesFade).clamp(0.0, 1.0);
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xffffffff),
                const Color(0xffffffff),
                Color.fromRGBO(255, 255, 255, 1 - more),
              ],
              stops: [0, hold, 1],
            ).createShader(bounds),
            child: list,
          );
        },
      );
    }
    if (cards != null) {
      list = NotificationTokensScope(tokens: cards, child: list);
    }
    return Positioned.fromRect(rect: rect, child: list);
  }

  /// A group as the theme shows it locked: Denial's stacked card, or a
  /// per-app group with its newest [ShellNotificationTokens.lockGroupRows]
  /// and a line for the rest. Its cross, where the theme draws one, clears
  /// it as a swipe does.
  /// The newest [limit] groups, or all of them when [limit] is null.
  static List<DesktopNotificationGroup> _newest(
    List<DesktopNotificationGroup> groups,
    int? limit,
  ) => limit == null ? groups : groups.take(limit).toList(growable: false);

  /// One group in the list: swiped aside, it leaves the history; a swipe up
  /// still opens the phone, and a tap asks for the PIN, then opens it.
  Widget _row(
    BuildContext context,
    WidgetRef ref,
    DesktopNotificationGroup group,
    ShellNotificationTokens tokens,
    NotificationPreviewMode preview,
  ) {
    final metrics = MobileUiMetrics.of(context);
    final notifications = ref.read(desktopNotificationsProvider.notifier);
    return Padding(
      key: ValueKey(group.key),
      padding: EdgeInsets.fromLTRB(
        metrics.visual(tokens.horizontalMargin),
        0,
        metrics.visual(tokens.horizontalMargin),
        metrics.visual(tokens.rowSpacing),
      ),
      child: Dismissible(
        key: ValueKey(group.key),
        direction: group.clearable
            ? MobileUiMetrics.notificationDismissDirection(context)
            : DismissDirection.none,
        confirmDismiss: (_) async {
          // The controller drops the rows when it can.
          notifications.dismissGroupFromHistory(group.key);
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
            preview,
            () => notifications.dismissGroupFromHistory(group.key),
          ),
        ),
      ),
    );
  }

  Widget _card(
    DesktopNotificationGroup group,
    ShellNotificationTokens tokens,
    NotificationPreviewMode preview,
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
      fade: fade,
      onDismiss: onDismiss,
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
        child: ScaleTransition(scale: _scale, child: widget.child),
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

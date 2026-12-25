part of 'notification_banner.dart';

/// A notification's actions, or in their place the field that its reply
/// action opens ([DesktopNotificationAction.replyKey]). Every card and row
/// draws its actions through this, so the field is the same everywhere.
class _NotificationActions extends ConsumerStatefulWidget {
  const _NotificationActions({
    required this.notification,
    required this.mobile,
    required this.onAction,
    required this.builder,
    super.key,
  });

  final DesktopNotification notification;
  final bool mobile;
  final ValueChanged<String> onAction;

  /// Draws the actions; `press` does what the one with that key does.
  final Widget Function(BuildContext context, ValueChanged<String> press)
  builder;

  @override
  ConsumerState<_NotificationActions> createState() =>
      _NotificationActionsState();
}

class _NotificationActionsState extends ConsumerState<_NotificationActions> {
  late final NotificationReplies _replies;

  /// Its own, beside the shared state: the same notification can show in two
  /// places at once, and only one has the keyboard.
  bool _typing = false;

  int get _id => widget.notification.id;

  @override
  void initState() {
    super.initState();
    _replies = ref.read(notificationRepliesProvider.notifier);
  }

  @override
  void didUpdateWidget(covariant _NotificationActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An update can take the action away.
    if (_typing && !widget.notification.takesReply) _leave();
  }

  @override
  void dispose() {
    if (_typing) _leave();
    super.dispose();
  }

  /// Providers cannot change while the tree does.
  void _leave() {
    final id = _id;
    _typing = false;
    scheduleMicrotask(() => _replies.close(id));
  }

  void _press(String key) {
    if (key != DesktopNotificationAction.replyKey) {
      widget.onAction(key);
      return;
    }
    _replies.open(_id);
    setState(() => _typing = true);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notificationRepliesProvider, (_, typing) {
      if (_typing && typing != _id) setState(() => _typing = false);
    });
    if (!_typing) return widget.builder(context, _press);
    return _NotificationReplyField(
      notification: widget.notification,
      mobile: widget.mobile,
      replies: _replies,
    );
  }
}

/// The field and "Send". It takes the keyboard as it opens, and closes when
/// it loses it: on a tap beside it, on Escape, and when the user puts the
/// on-screen keyboard away. The words stay in [NotificationReplies].
class _NotificationReplyField extends ConsumerStatefulWidget {
  const _NotificationReplyField({
    required this.notification,
    required this.mobile,
    required this.replies,
  });

  final DesktopNotification notification;
  final bool mobile;
  final NotificationReplies replies;

  @override
  ConsumerState<_NotificationReplyField> createState() =>
      _NotificationReplyFieldState();
}

class _NotificationReplyFieldState
    extends ConsumerState<_NotificationReplyField> {
  /// More lines than this scroll inside the field, so that the card stays
  /// clear of the keyboard.
  static const _maxLines = 3;

  /// How far the keyboard stands up, as it is drawn.
  late final ValueListenable<double> _keyboard;
  late final TextEditingController _text;
  final _focus = FocusNode(debugLabel: 'Notification reply');
  bool _focused = false;

  int get _id => widget.notification.id;

  @override
  void initState() {
    super.initState();
    final draft = widget.replies.draft(_id);
    _text = TextEditingController.fromValue(
      TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      ),
    )..addListener(() => widget.replies.write(_id, _text.text));
    _focus.addListener(_focusChanged);
    _keyboard = ref.read(referenceShellProvider.notifier).edgePanelExtent
      ..addListener(_reveal);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _reveal(duration: Motion.pill);
    });
  }

  @override
  void didUpdateWidget(covariant _NotificationReplyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The words it opened with had been sent, and now they went out.
    if (_text.text.isNotEmpty && widget.replies.draft(_id).isEmpty) {
      scheduleMicrotask(_close);
    }
  }

  @override
  void dispose() {
    _keyboard.removeListener(_reveal);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (_focused && !_focus.hasFocus) _close();
    _focused = _focus.hasFocus;
  }

  void _close() => widget.replies.close(_id);

  void _send() => widget.replies.send(_id);

  /// Scrolls a list so that the field stands above the keyboard. A banner is
  /// in no list, and stands at the top.
  void _reveal({Duration duration = Duration.zero}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = mounted ? context.findRenderObject() : null;
      if (box is! RenderBox || Scrollable.maybeOf(context) == null) return;
      final covered =
          _keyboard.value / ShadeReferenceGeometry.scaleOf(context);
      box.showOnScreen(
        rect: Offset.zero & Size(box.size.width, box.size.height + covered),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : duration,
        curve: Motion.standard,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = MobileNotificationMetrics.of(context);
    final scale = widget.mobile ? MobileUiMetrics.of(context).visual(1) : 1.0;
    final words =
        widget.mobile &&
        tokens.actionStyle == ShellNotificationActionStyle.words;
    final send = context.l10n.notificationReplySend;
    // A press beside the letters is still a press on the field: it does not
    // open the app, and a drag over the words does not clear the card.
    return TextFieldTapRegion(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focus.requestFocus,
        onHorizontalDragStart: (_) {},
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: _field(context, tokens, scale)),
            SizedBox(
              width: scale * (words ? tokens.contentGap : tokens.actionSpacing),
            ),
            if (words)
              _NotificationWordActions(
                actions: [(label: send, onPressed: _send)],
              )
            else
              SizedBox(
                height: _NotificationActionsMetrics.height(
                  context,
                  mobile: widget.mobile,
                ),
                child: _NotificationActionButton(
                  label: send,
                  mobile: widget.mobile,
                  fontSize: _NotificationActionsMetrics.fontSize(
                    context,
                    mobile: widget.mobile,
                  ),
                  visualScale: scale,
                  textColor: widget.mobile
                      ? context.shellColors.textPrimary
                      : null,
                  onPressed: _send,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    BuildContext context,
    ShellNotificationTokens tokens,
    double scale,
  ) {
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final fill = theme.surface(ShellSurfaceTier.tier2);
    final label = widget.notification.actions
        .firstWhere((action) => action.isReply)
        .label;
    final style = widget.mobile
        ? ShellText.base.copyWith(
            color: colors.textPrimary,
            fontSize: tokens.bodyFontSize,
            height: tokens.bodyHeight,
          )
        : theme.text.base;
    final editor = KeyboardOnTap(
      focusNode: _focus,
      child: EditableText(
        controller: _text,
        focusNode: _focus,
        mouseCursor: SystemMouseCursors.text,
        minLines: 1,
        maxLines: _maxLines,
        // Enter sends, on every keyboard.
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.send,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [_wholeReply],
        // Sending decides if the field closes, not the key.
        onEditingComplete: () {},
        onSubmitted: (_) => _send(),
        style: style,
        cursorColor: theme.caret,
        backgroundCursorColor: colors.textSecondary,
        selectionColor: theme.selectionOn(
          theme.accentPalette.container,
          ink: colors.textPrimary,
          field: fill,
        ),
      ),
    );
    return Semantics(
      textField: true,
      label: label,
      child: Container(
        constraints: BoxConstraints(
          minHeight: _NotificationActionsMetrics.height(
            context,
            mobile: widget.mobile,
          ),
        ),
        alignment: AlignmentDirectional.centerStart,
        padding: EdgeInsets.symmetric(
          horizontal: tokens.contentGap * scale,
          vertical: tokens.copySpacing * scale,
        ),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: theme.borderRadius(tokens.actionRadius * scale),
          // It has the keyboard for as long as it shows.
          border: theme.flowBorder(focused: true),
        ),
        child: Shortcuts(
          // The card under the field opens its app on these keys.
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter):
                DoNothingAndStopPropagationTextIntent(),
            SingleActivator(LogicalKeyboardKey.space):
                DoNothingAndStopPropagationTextIntent(),
          },
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _close,
            },
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                ListenableBuilder(
                  listenable: _text,
                  builder: (context, _) => _text.text.isEmpty
                      ? ExcludeSemantics(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style.copyWith(color: colors.textTertiary),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                editor,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Nothing is ever cut to fit: what makes it too long is not taken.
  static final _wholeReply = TextInputFormatter.withFunction(
    (before, after) =>
        fitsUtf8ByteLimit(
          after.text,
          DesktopNotificationsController.maxReplyBytes,
        )
        ? after
        : before,
  );
}

/// Room at the end of a list for the keyboard, while the user types on one of
/// its notifications: so the last one can stand above it too.
class NotificationReplySpace extends ConsumerWidget {
  const NotificationReplySpace({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typing = ref.watch(
      notificationRepliesProvider.select((typing) => typing != null),
    );
    if (!typing) return const SizedBox.shrink();
    return CustomSingleChildLayout(
      delegate: _KeyboardRoom(
        ref.read(referenceShellProvider.notifier).edgePanelExtent,
        ShadeReferenceGeometry.scaleOf(context),
      ),
    );
  }
}

/// As high as the keyboard stands, in the units of a viewport laid out at
/// [scale]. It follows the keyboard in layout, without a build.
class _KeyboardRoom extends SingleChildLayoutDelegate {
  _KeyboardRoom(this.extent, this.scale) : super(relayout: extent);

  final ValueListenable<double> extent;
  final double scale;

  @override
  Size getSize(BoxConstraints constraints) =>
      constraints.constrain(Size(constraints.maxWidth, extent.value / scale));

  @override
  bool shouldRelayout(_KeyboardRoom oldDelegate) =>
      oldDelegate.extent != extent || oldDelegate.scale != scale;
}

/// The row of actions, and the field in its place.
abstract final class _NotificationActionsMetrics {
  static double height(BuildContext context, {required bool mobile}) => mobile
      ? MobileUiMetrics.of(context)
            .visual(MobileNotificationMetrics.of(context).actionHeight)
      : 34;

  static double fontSize(BuildContext context, {required bool mobile}) =>
      mobile ? MobileNotificationMetrics.of(context).actionFontSize : 12;
}

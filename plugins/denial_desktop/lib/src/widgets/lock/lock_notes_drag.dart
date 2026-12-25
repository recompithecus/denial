part of 'lock_screen_layer.dart';

/// Which drags the lock screen's notification list takes. The face's pan
/// owns every drag on the phone's lock screen: a scroll recognizer of the
/// list's own would win the gesture arena for good and leave no swipe to
/// open the PIN from a card. So the face offers each drag here first. A
/// drag that starts on the list and moves the way the list still has cards
/// to show scrolls it, to its end and no further; any other drag moves the
/// face and opens the PIN, as before.
class _LockNotesDrag {
  /// The list's scroll position; [_LockNotifications] attaches it.
  final controller = ScrollController();

  /// The list's viewport, to tell a drag on it from one beside it.
  final viewport = GlobalKey(debugLabel: 'lock notes');

  Offset? _down;
  Drag? _drag;

  /// The foot of the screen, where the swipe pill is.
  static const double _pillReach =
      ReferenceShellMetrics.gestureHitHeight +
      ReferenceShellMetrics.gestureBottomInset;

  /// Where the finger came down on a face [height] tall. From the swipe
  /// pill it always moves the face: a list that covers the screen, or has
  /// no near end, leaves that way to the PIN.
  void down(DragDownDetails details, double height) =>
      _down = details.localPosition.dy < height - _pillReach
      ? details.globalPosition
      : null;

  /// Whether the list takes the drag the pan just accepted at
  /// [globalPosition]: the way it moved from [down] decides.
  bool start(Offset globalPosition, Duration? timeStamp) {
    final down = _down;
    _down = null;
    if (down == null || !_takes(down, globalPosition.dy - down.dy)) {
      return false;
    }
    _drag = controller.position.drag(
      DragStartDetails(globalPosition: down, sourceTimeStamp: timeStamp),
      () => _drag = null,
    );
    return true;
  }

  /// Moves the list, when it took the drag.
  void update(DragUpdateDetails details) => _drag?.update(
    DragUpdateDetails(
      globalPosition: details.globalPosition,
      delta: Offset(0, details.delta.dy),
      primaryDelta: details.delta.dy,
      sourceTimeStamp: details.sourceTimeStamp,
    ),
  );

  /// Lets the list glide to a stop, when it took the drag.
  void end(DragEndDetails details) {
    final dy = details.velocity.pixelsPerSecond.dy;
    _drag?.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(0, dy)),
        primaryVelocity: dy,
      ),
    );
  }

  void cancel() {
    _down = null;
    _drag?.cancel();
  }

  /// A drag from [from] by [dy] scrolls the list: it starts on the list and
  /// the list has more to show that way.
  bool _takes(Offset from, double dy) {
    if (dy == 0 || !controller.hasClients) return false;
    final box = viewport.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.hasSize ||
        !(Offset.zero & box.size).contains(box.globalToLocal(from))) {
      return false;
    }
    final position = controller.position;
    // A finger moving up shows later cards, unless the list grows upward.
    final later = axisDirectionIsReversed(position.axisDirection)
        ? dy > 0
        : dy < 0;
    return later
        ? position.pixels < position.maxScrollExtent
        : position.pixels > position.minScrollExtent;
  }

  void dispose() {
    _drag?.cancel();
    controller.dispose();
  }
}

/// The list's own scrolling: none from the user, since the face hands it
/// its drags ([_LockNotesDrag]), and so no scroll recognizer to take them
/// first; the glide after a drag stops at the ends.
class _LockNotesPhysics extends ClampingScrollPhysics {
  const _LockNotesPhysics({super.parent});

  @override
  _LockNotesPhysics applyTo(ScrollPhysics? ancestor) =>
      _LockNotesPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => false;
}

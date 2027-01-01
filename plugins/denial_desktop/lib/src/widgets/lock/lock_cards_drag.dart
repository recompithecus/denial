part of 'lock_screen_layer.dart';

// Listen across the face: by the first frame a finger can be past the
// card it started on. Keep the list itself in its original bounds.
Widget _lockCardDragArea(
  BuildContext context, {
  required ScrollController scroll,
  required Rect place,
  required double margin,
  required Widget child,
}) => Positioned.fill(
  child: RawGestureDetector(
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
    child: Stack(
      children: [Positioned.fromRect(rect: place, child: child)],
    ),
  ),
);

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

part of 'lock_screen_layer.dart';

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

  /// The cards' sides: a drag that starts beside them is the face's.
  double left = 0.0;
  double right = 0.0;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _scroll.position.maxScrollExtent > 0.0 &&
      event.localPosition.dx >= left &&
      event.localPosition.dx <= right &&
      super.isPointerAllowed(event);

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

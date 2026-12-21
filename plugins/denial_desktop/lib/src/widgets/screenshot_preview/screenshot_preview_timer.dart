/// The preview card's time on screen: the banner's five seconds, held while
/// a finger or the pointer is on the card, and at least two seconds left
/// once it is let go. A value: every change returns a new timer.
class ScreenshotPreviewTimer {
  const ScreenshotPreviewTimer._(this._left, this._since);

  /// A timer of [length] that runs from [now].
  factory ScreenshotPreviewTimer.start(
    Duration now, {
    Duration length = shown,
  }) => ScreenshotPreviewTimer._(length, now);

  /// The mobile banner's time on screen.
  static const Duration shown = Duration(seconds: 5);

  /// A card with private details found: the words take longer to read.
  static const Duration withFinds = Duration(seconds: 8);

  /// What is left at least when a held card is let go.
  static const Duration afterHold = Duration(seconds: 2);

  /// Time left when it was held, or at [_since] while it runs.
  final Duration _left;

  /// When it last started running; null while held.
  final Duration? _since;

  bool get held => _since == null;

  /// Time left at [now].
  Duration remaining(Duration now) {
    final since = _since;
    if (since == null) return _left;
    final left = _left - (now - since);
    return left.isNegative ? Duration.zero : left;
  }

  /// When the card leaves, or null while held.
  Duration? get deadline {
    final since = _since;
    return since == null ? null : since + _left;
  }

  /// Starts again with [length] from [now]; a held card stays held.
  ScreenshotPreviewTimer restart(Duration now, Duration length) => held
      ? ScreenshotPreviewTimer._(length, null)
      : ScreenshotPreviewTimer._(length, now);

  /// A finger or the pointer is on the card.
  ScreenshotPreviewTimer hold(Duration now) =>
      held ? this : ScreenshotPreviewTimer._(remaining(now), null);

  /// The card is let go: it runs again with at least [afterHold] left.
  ScreenshotPreviewTimer release(Duration now) {
    if (!held) return this;
    final left = _left < afterHold ? afterHold : _left;
    return ScreenshotPreviewTimer._(left, now);
  }
}

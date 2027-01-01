/// What one of Denial's own overlays asks of the phone's shell, read from
/// its layer-shell namespace: the overlay's id (`dev.denial.<Name>`), then
/// hints, each after a `;`. An overlay without hints is a card the shell
/// sets on the bottom edge, fades in and frames, as before; a hint it does
/// not know is ignored.
///
/// - `own-entrance`: the overlay animates its own entrance, such as a sheet
///   that rises; the shell does not fade it in. The dim still fades.
/// - `fills-screen`: the overlay's surface takes the whole screen above
///   the keyboard, the status bar's strip included, and draws what is
///   around its card itself. The shell draws no glass under it, and the
///   taps around the card are the overlay's (but the home gesture's strip).
class SystemOverlayHints {
  const SystemOverlayHints({
    required this.id,
    this.ownEntrance = false,
    this.fillsScreen = false,
  });

  factory SystemOverlayHints.of(String namespace) {
    final parts = namespace.split(';');
    final hints = parts.skip(1).map((hint) => hint.trim()).toSet();
    return SystemOverlayHints(
      id: parts.first,
      ownEntrance: hints.contains('own-entrance'),
      fillsScreen: hints.contains('fills-screen'),
    );
  }

  /// The overlay's id, without its hints.
  final String id;
  final bool ownEntrance;
  final bool fillsScreen;
}

part of 'reference_shell_controller.dart';

extension ReferencePhoneSplit on ReferenceShellController {
  void chooseSplitPartner(DenialWindow window) {
    if (!state.overviewVisible ||
        state.lockLayerVisible ||
        !state.canPair(window)) {
      return;
    }
    state = state.copyWith(splitSelection: window.objectId);
    _deck.reorder(_presentedOrder(), ShellSprings.appStrip);
  }

  void cancelSplitSelection() {
    if (state.splitSelection == null) return;
    state = state.copyWith(clearSelection: true);
    _deck.reorder(_presentedOrder(), ShellSprings.appStrip);
  }

  void _openPair(DenialWindow second) {
    final first = state.windowByObjectId(state.splitSelection);
    if (first == null ||
        !state.canPair(second) ||
        first.objectId == second.objectId) {
      cancelSplitSelection();
      return;
    }
    state = state.copyWith(
      phoneSplit: PhoneSplit(second.objectId, first.objectId),
      clearSelection: true,
    );
    focusWindow(second);
  }

  void settleSplit(PhoneSplit original, PhoneSplit next) {
    if (state.activeSplit?.pair != original || state.lockLayerVisible) return;
    state = state.copyWith(phoneSplit: next);
  }

  void leaveSplit(PhoneSplit original, int keep) {
    if (state.activeSplit?.pair != original || state.lockLayerVisible) return;
    final window = state.windowByObjectId(keep);
    if (window == null) return;
    state = state.copyWith(clearPhoneSplit: true, foregroundObjectId: keep);
    _platform.focusWindow(window);
  }

  /// Focus restores a minimized app. Restore its partner first, so the
  /// requested app still has the last word on keyboard focus.
  void _restorePartner(DenialWindow window) {
    final pair = state.availableSplit?.pair;
    if (pair == null || !pair.contains(window.objectId)) return;
    final other = state.windowByObjectId(pair.other(window.objectId));
    if (other != null && other.minimized) _bridge.focusWindow(other);
  }
}

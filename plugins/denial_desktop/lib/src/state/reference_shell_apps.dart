part of 'reference_shell_controller.dart';

extension ReferenceShellApps on ReferenceShellController {
  int? beginAppLaunch({
    required String appName,
    required String? iconPath,
    required Iterable<String> expectedAppIds,
    Rect? sourceRect,
    String? sourceItemId,
  }) {
    return _beginLauncherTransition(
      appName: appName,
      iconPath: iconPath,
      expectedAppIds: expectedAppIds,
      sourceRect: sourceRect,
      sourceItemId: sourceItemId,
    );
  }

  /// Focuses an already-open application through the same coherent launcher
  /// transition used for a newly-created application window.
  int? activateAppFromLauncher({
    required DenialWindow window,
    required String appName,
    required String? iconPath,
    Rect? sourceRect,
    String? sourceItemId,
  }) {
    if (!window.isUserApp) {
      return null;
    }
    return _beginLauncherTransition(
      appName: appName,
      iconPath: iconPath,
      expectedAppIds: <String>[window.appId],
      targetWindow: window,
      sourceRect: sourceRect,
      sourceItemId: sourceItemId,
    );
  }

  int? _beginLauncherTransition({
    required String appName,
    required String? iconPath,
    required Iterable<String> expectedAppIds,
    DenialWindow? targetWindow,
    Rect? sourceRect,
    String? sourceItemId,
  }) {
    if (state.lockLayerVisible || state.launchRequest != null) {
      return null;
    }

    final requestId = _nextLaunchRequestId++;
    final request = AppLaunchRequest(
      requestId: requestId,
      appName: appName,
      iconPath: iconPath,
      expectedAppIds: expectedAppIds,
      existingObjectIds: state.openAppWindows.map((window) => window.objectId),
      targetObjectId: targetWindow?.objectId,
      sourceRect: sourceRect,
      sourceItemId: sourceItemId,
    );

    _endFingerGesture();
    _releaseAppSwitchOrder();
    _launchRequestTimer?.cancel();
    final generation = _buildGeneration;
    _launchRequestTimer = Timer(
      ReferenceShellController._launchRequestTimeout,
      () {
        if (_active(generation)) {
          failAppLaunch(requestId);
        }
      },
    );

    state = state.copyWith(
      launchRequest: request,
      foregroundObjectId: targetWindow?.objectId,
      launchingObjectId: targetWindow?.objectId,
      clearLaunchingObjectId: targetWindow == null,
      overviewVisible: false,
      gesture: GestureDragPhase.idle,
      quickSettingsVisible: false,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
      edgePanelVisible: false,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      edgePanelScrollActive: false,
      homeTransitionActive: false,
    );
    if (targetWindow != null) {
      _backgroundLaunchAppIds.remove(
        AppLaunchRequest.normalizeAppId(targetWindow.appId),
      );
      _platform.focusWindow(targetWindow);
    }
    return requestId;
  }

  void failAppLaunch(int requestId) {
    if (state.launchRequest?.requestId != requestId) {
      return;
    }
    _launchRequestTimer?.cancel();
    _launchRequestTimer = null;
    state = state.copyWith(
      clearLaunchRequest: true,
      clearLaunchingObjectId: true,
    );
  }

  /// Opens recents, continuing [releaseVelocity] (logical pixels per second,
  /// negative upward). Out of an app, the app settles into its card and the
  /// previous app comes to the centre; from home, the cards slide in from
  /// beside the screen.
  void openOverview({double releaseVelocity = 0}) {
    _releaseAppSwitchOrder();
    if (state.overviewVisible) {
      resetGestureDrag(releaseVelocity: releaseVelocity);
    } else {
      _gestureReleaseVelocity = releaseVelocity;
      final rate = _openRate(releaseVelocity);
      if (_hold == _DeckHold.none) _finishNearRest();
      final caught = _hold == _DeckHold.open
          ? _liftCaught
          : _deck.presenting.value;
      final front = _deck.indexOf(state.deckAppOf(state.foregroundObjectId));
      _endFingerGesture();
      if (front == null) _takeFromHome(lift: true);
      if (front == null && !_deck.presenting.value) _deck.enterFromHome();
      // Velocity away from the target would first carry the cards back.
      final toward = rate > 0 ? rate : 0.0;
      // From home recents slides in; out of an app the app shrinks into it.
      final slides = _deck.homeward.value > 0;
      _deck.open.settle(
        1,
        ShellSprings.recentsOpen,
        velocity: slides ? 0 : toward,
      );
      _deck.homeward.settle(
        0,
        ShellSprings.recentsOpen,
        velocity: slides ? -toward : 0,
      );
      _deck.attached.settle(1, ShellSprings.appStrip);
      // Out of an app the previous app comes to the middle; otherwise the
      // row settles on the card nearest, never on home.
      final last = _deck.length - 1;
      final row = _deck.row;
      final target = front != null && !caught
          ? (front > 0 ? front - 1 : math.min(last, front + 1))
          : row.target.round().clamp(0, math.max(0, last));
      if (last >= 0 && row.target != target) {
        row.settle(target.toDouble(), ShellSprings.recentsOpen);
      }
      state = state.copyWith(
        overviewVisible: true,
        homeTransitionActive: false,
        gesture: GestureDragPhase.idle,
        quickSettingsVisible: false,
        quickSettingsDragged: false,
        quickSettingsDragActive: false,
        edgePanelVisible: false,
        edgePanelDragged: false,
        edgePanelDragActive: false,
        edgePanelScrollActive: false,
      );
    }
  }

  /// Begins the transition home. The app in front flies from wherever the
  /// deck has it into its home icon, continuing [releaseVelocity] (logical
  /// pixels per second, negative upward), and the flight then calls
  /// [completeHomeTransition]. A launch still in progress shrinks back into
  /// its icon instead.
  void goHome({double releaseVelocity = 0}) {
    if (state.homeTransitionActive) {
      resetGestureDrag(releaseVelocity: releaseVelocity);
      return;
    }
    _gestureReleaseVelocity = releaseVelocity;
    _releaseAppSwitchOrder();
    // A flick too quick for the deck to follow still leaves at its speed.
    final rate = _hold == _DeckHold.open || !_deck.open.moving
        ? _openRate(releaseVelocity)
        : _deck.open.velocity;
    _endFingerGesture();
    final launchRequest = state.launchRequest;
    if (launchRequest != null) {
      _launchRequestTimer?.cancel();
      _launchRequestTimer = null;
      _backgroundLaunchAppIds.addAll(launchRequest.expectedAppIds);
      state = state.copyWith(
        clearLaunchRequest: true,
        clearLaunchingObjectId: true,
        clearForegroundObjectId: true,
        homeTransitionActive: false,
        overviewVisible: false,
        gesture: GestureDragPhase.idle,
        quickSettingsVisible: false,
        quickSettingsDragged: false,
        quickSettingsDragActive: false,
        edgePanelVisible: false,
        edgePanelDragged: false,
        edgePanelDragActive: false,
        edgePanelScrollActive: false,
      );
      return;
    }
    // The app in front flies into its icon from wherever the deck has it,
    // with any window riding on its card; the rest of the deck settles away.
    final front = state.deckAppOf(state.foregroundObjectId);
    if (front != null) _deck.sendHome(front, openRate: rate);
    _deck.open.settle(
      0,
      ShellSprings.recentsClose,
      velocity: rate < 0 ? rate : 0,
    );
    // Clear the foreground now so home shows immediately beneath the flying
    // app.
    state = state.copyWith(
      homeTransitionActive: true,
      overviewVisible: false,
      gesture: GestureDragPhase.idle,
      quickSettingsVisible: false,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
      edgePanelVisible: false,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      edgePanelScrollActive: false,
      clearForegroundObjectId: true,
    );
  }

  void completeHomeTransition() {
    if (!state.homeTransitionActive) {
      return;
    }
    state = state.copyWith(homeTransitionActive: false);
  }

  /// Closes recents for home: the cards slide out beside the screen.
  void closeOverview() {
    if (state.overviewVisible) {
      _endFingerGesture();
      _deck.homeward.settle(1, ShellSprings.appStrip);
      state = state.copyWith(
        overviewVisible: false,
        gesture: GestureDragPhase.idle,
        quickSettingsDragActive: false,
        edgePanelVisible: false,
        edgePanelDragged: false,
        edgePanelDragActive: false,
        edgePanelScrollActive: false,
        clearForegroundObjectId: true,
      );
    }
  }

  /// Performs the system Back action on [ReferenceShellState.backTarget].
  /// Returns false when nothing can go back.
  bool navigateBack() {
    switch (state.backTarget) {
      case MobileBackTarget.none:
        return false;
      case MobileBackTarget.keyboard:
        // A user dismissal, as when the keyboard is dragged closed: the
        // application learns its editor's panel was dismissed.
        dismissEdgePanel();
      case MobileBackTarget.systemOverlay:
        return dismissSystemOverlay();
      case MobileBackTarget.shade:
        closeQuickSettings();
      case MobileBackTarget.overview:
        if (state.splitSelection != null) {
          cancelSplitSelection();
        } else {
          closeOverview();
        }
      case MobileBackTarget.app:
        final window = state.primaryWindow;
        if (window == null) return false;
        _platform.navigateBack(window);
    }
    return true;
  }

  /// Sends Back to Denial's own dialog, which cancels it. Returns false when
  /// none is up.
  bool dismissSystemOverlay() {
    final overlay = state.systemOverlay;
    if (overlay == null || state.lockLayerVisible) return false;
    _platform.navigateBack(overlay);
    return true;
  }

  void closeWindow(DenialWindow window) {
    if (state.overviewVisible && state.openAppWindowCount <= 1) {
      closeOverview();
    }
    _platform.closeWindow(window);
  }

  /// A card thrown away in recents, still on its way out: the row closes
  /// its gap at once, so the next app comes to the centre while the card
  /// leaves. [dismissFromRecents] follows once the card is gone.
  void leaveRecents(DenialWindow window) {
    _dismissedIds.add(window.objectId);
    _deck.leave(window.objectId, ShellSprings.appStrip);
  }

  /// A card swiped away in recents has left the screen: the app closes with
  /// the windows riding on its card. Recents with no app left closes for
  /// home.
  void dismissFromRecents(DenialWindow window) {
    final pair = state.availableSplit?.pair;
    if (pair != null && pair.anchor == window.objectId) {
      final partner = state.windowByObjectId(pair.partner);
      if (partner != null) _platform.closeWindow(partner);
    }
    final riding = state.deckWindowsOver(window.objectId);
    _dismissedIds.add(window.objectId);
    _deck.left(window.objectId);
    _deck.reorder(_presentedOrder(), ShellSprings.appStrip);
    if (_deck.length == 0) closeOverview();
    for (final over in riding.reversed) {
      _platform.closeWindow(over);
    }
    _platform.closeWindow(window);
  }

  /// A card tapped in recents: recents closes around it as the row brings it
  /// to the centre, each continuing whatever motion it has. A swipe up takes
  /// it back.
  void openFromRecents(DenialWindow window) {
    final index = _deck.indexOf(window.objectId);
    if (index == null || !window.isUserApp) return;
    if (state.splitSelection != null) {
      _openPair(window);
      return;
    }
    focusWindow(state.deckFocusOf(window.objectId) ?? window);
  }

  void focusWindow(DenialWindow window) {
    if (!window.isUserApp) {
      return;
    }
    // A desk window takes the native focus; the phone shows what it showed.
    if (_onDesk(window)) {
      _platform.focusWindow(window);
      return;
    }

    _backgroundLaunchAppIds.remove(
      AppLaunchRequest.normalizeAppId(window.appId),
    );
    _appSwitchOrderTimer?.cancel();
    _appSwitchOrderTimer = null;
    _restorePartner(window);
    final next = _activateWindowState(state, window);
    state = next.appSwitchOrder.isNotEmpty
        ? next.copyWith(appSwitchOrder: const <int>[])
        : next;
    _platform.focusWindow(window);
  }

  /// Mirrors the compositor dropping keyboard focus after this window is
  /// minimized. A later native activation remains authoritative.
  void releaseWindowFocus(DenialWindow window) {
    _platform.releaseWindowFocus(window);
    if (state.foregroundObjectId != window.objectId) {
      return;
    }
    state = state.copyWith(clearForegroundObjectId: true);
  }

  ReferenceShellState _activateWindowState(
    ReferenceShellState current,
    DenialWindow window,
  ) {
    _endFingerGesture();
    // A deck in motion brings the app to fill the screen from where it is.
    final index = _deck.indexOf(current.deckAppOf(window.objectId));
    if (_deck.presenting.value && index != null) {
      _deck.row.settle(index.toDouble(), ShellSprings.appStrip);
      _deck.open.settle(0, ShellSprings.recentsClose);
      _deck.homeward.settle(0, ShellSprings.appStrip);
    }
    return current.copyWith(
      foregroundObjectId: window.objectId,
      homeTransitionActive: false,
      overviewVisible: false,
      gesture: GestureDragPhase.idle,
      quickSettingsVisible: false,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
      edgePanelVisible: false,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      edgePanelScrollActive: false,
    );
  }

  ReferenceShellState _applyNativeWindowActivated(
    ReferenceShellState current,
    int windowId,
  ) {
    // Closing the native focused window can activate its neighbor. Recents
    // keeps ownership of presentation until the user selects a card or leaves;
    // an automatic focus fallback must not interrupt the removal reflow.
    if (current.overviewVisible) {
      return current;
    }
    for (final window in current.windows) {
      if (window.windowId == windowId && window.isUserApp) {
        final appId = AppLaunchRequest.normalizeAppId(window.appId);
        if (_backgroundLaunchAppIds.remove(appId)) {
          return current;
        }
        // Activation of the switch target confirms it and changes nothing
        // on screen, even while a swipe moves it. Any other app taking focus
        // ends the switch sequence.
        if (window.objectId != current.foregroundObjectId) {
          _appSwitchOrderTimer?.cancel();
          _appSwitchOrderTimer = null;
          final next = current.appSwitchOrder.isNotEmpty
              ? current.copyWith(appSwitchOrder: const <int>[])
              : current;
          return _activateWindowState(next, window);
        }
        return current;
      }
    }
    return current;
  }
}

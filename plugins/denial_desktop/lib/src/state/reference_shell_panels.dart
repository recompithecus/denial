part of 'reference_shell_controller.dart';

extension ReferenceShellPanels on ReferenceShellController {
  void openQuickSettings({double releaseVelocity = 0}) {
    if (state.quickSettingsVisible &&
        !state.quickSettingsDragged &&
        !state.quickSettingsDragActive) {
      return;
    }

    _quickSettingsReleaseVelocity = releaseVelocity;
    _endFingerGesture();
    // Recents stays open beneath the shade, as on Android.
    state = state.copyWith(
      quickSettingsVisible: true,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
      gesture: GestureDragPhase.idle,
      edgePanelVisible: false,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      edgePanelScrollActive: false,
    );
  }

  /// Opens the shade on its notification page.
  void openNotificationShade() {
    _shadeOpensNotifications = true;
    openQuickSettings();
  }

  void closeQuickSettings({double releaseVelocity = 0}) {
    if (!state.quickSettingsVisible &&
        !state.quickSettingsDragged &&
        !state.quickSettingsDragActive) {
      return;
    }

    _quickSettingsReleaseVelocity = releaseVelocity;
    state = state.copyWith(
      quickSettingsVisible: false,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
    );
  }

  void startQuickSettingsDrag({double? progress}) {
    // A drag can interrupt the settling spring. Continue from the painted
    // position supplied by the shade rather than jumping to its target state.
    final initialProgress =
        (progress ??
                (state.quickSettingsVisible ? 1.0 : _quickSettingsDrag.value))
            .clamp(0.0, 1.0)
            .toDouble();
    _quickSettingsDragStartedOpen = initialProgress >= 1.0;
    _quickSettingsDragMoved = false;
    // The shade follows the drag from its first frame.
    _quickSettingsDrag.value = initialProgress;
    state = state.copyWith(
      quickSettingsDragged: initialProgress > 0.0,
      quickSettingsVisible: false,
      quickSettingsDragActive: true,
    );
  }

  void updateQuickSettingsDrag(Offset delta) {
    if (delta == Offset.zero) {
      return;
    }

    _quickSettingsDragMoved = true;
    const distance = ReferenceShellMetrics.quickSettingsDragDistance;
    final current = state.quickSettingsVisible
        ? distance
        : _quickSettingsDrag.value * distance;
    final dy = (current + delta.dy).clamp(0.0, distance).toDouble();
    if (dy == current && !state.quickSettingsVisible) {
      return;
    }

    _quickSettingsDrag.value = dy / distance;
    // The shell state changes only when the drag takes over or crosses
    // closed, never on every frame of it.
    final dragged = dy > 0.0;
    final shell = state;
    if (shell.quickSettingsVisible ||
        shell.quickSettingsDragged != dragged ||
        !shell.quickSettingsDragActive ||
        shell.gesture != GestureDragPhase.idle ||
        shell.edgePanelVisible ||
        shell.edgePanelDragged ||
        shell.edgePanelDragActive ||
        shell.edgePanelScrollActive) {
      state = shell.copyWith(
        quickSettingsVisible: false,
        quickSettingsDragged: dragged,
        quickSettingsDragActive: true,
        gesture: GestureDragPhase.idle,
        edgePanelVisible: false,
        edgePanelDragged: false,
        edgePanelDragActive: false,
        edgePanelScrollActive: false,
      );
    }
  }

  void endQuickSettingsDrag(double velocity) {
    final drag = state.quickSettingsVisible && !_quickSettingsDragMoved
        ? ReferenceShellMetrics.quickSettingsDragDistance
        : _quickSettingsDrag.value *
              ReferenceShellMetrics.quickSettingsDragDistance;
    final flickOpen =
        velocity >= ReferenceShellController._quickSettingsFlickVelocity;
    final flickClose =
        velocity <= -ReferenceShellController._quickSettingsFlickVelocity;
    final shouldOpen =
        !flickClose &&
        ((_quickSettingsDragStartedOpen && !_quickSettingsDragMoved) ||
            drag >= ReferenceShellController._quickSettingsOpenDistance ||
            flickOpen);
    _quickSettingsDragStartedOpen = false;
    _quickSettingsDragMoved = false;
    if (shouldOpen) {
      openQuickSettings(releaseVelocity: velocity);
    } else {
      closeQuickSettings(releaseVelocity: velocity);
    }
  }

  void openEdgePanel() {
    if (!state.locked &&
        _providers.read(inputDeckProvider).activeOutput != null) {
      return;
    }
    if (state.edgePanelVisible &&
        !state.edgePanelDragged &&
        !state.edgePanelDragActive) {
      return;
    }

    _endFingerGesture();
    state = state.copyWith(
      edgePanelVisible: true,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      overviewVisible: false,
      gesture: GestureDragPhase.idle,
      quickSettingsVisible: false,
      quickSettingsDragged: false,
      quickSettingsDragActive: false,
    );
  }

  /// Dismisses the software keyboard as a user action, informing any active
  /// editor that its panel was dismissed.
  void dismissEdgePanel() {
    if (!state.edgePanelVisible &&
        !state.edgePanelDragged &&
        !state.edgePanelDragActive &&
        !state.edgePanelScrollActive) {
      return;
    }
    final input = _lastTextInput;
    if (input != null && input.active) {
      _dismissKeyboard(input.activationSerial);
    }
    closeEdgePanel();
  }

  /// The user closed the keyboard over an editor. A shell field lets go of
  /// focus, as a field with no keyboard cannot be typed into on a phone; a
  /// tap focuses it and brings the keyboard back. An application's editor
  /// decides for itself.
  void _dismissKeyboard(int activationSerial) {
    _bridge.dismissKeyboardPanel(activationSerial);
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorStateOfType<EditableTextState>() != null) {
      // Back to what had focus before the field, such as the lock screen
      // that takes Enter.
      focus!.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    }
  }

  void closeEdgePanel() {
    if (!state.edgePanelVisible &&
        !state.edgePanelDragged &&
        !state.edgePanelDragActive &&
        !state.edgePanelScrollActive) {
      return;
    }

    state = state.copyWith(
      edgePanelVisible: false,
      edgePanelDragged: false,
      edgePanelDragActive: false,
      edgePanelScrollActive: false,
    );
  }

  void startEdgePanelViewportScroll() {
    if (!state.edgePanelVisible || state.edgePanelScrollActive) {
      return;
    }
    state = state.copyWith(edgePanelScrollActive: true);
  }

  void updateEdgePanelViewportScroll(double delta, double maxScroll) {
    if (!state.edgePanelVisible || delta == 0.0 || maxScroll <= 0.0) {
      return;
    }

    final next = (_edgePanelViewportScroll.value + delta)
        .clamp(0.0, maxScroll)
        .toDouble();
    if (next == _edgePanelViewportScroll.value) {
      return;
    }

    _edgePanelViewportScroll.value = next;
  }

  void endEdgePanelViewportScroll() {
    if (!state.edgePanelScrollActive) {
      return;
    }
    state = state.copyWith(edgePanelScrollActive: false);
  }

  /// A swipe from the bottom edge over a full-screen app brings the tucked
  /// gesture pills back without acting; they step aside again unless a
  /// finger takes them in time.
  void revealGesturePills() {
    if (!state.gesturePillsTucked) return;
    state = state.copyWith(gesturePillsRevealed: true);
    _scheduleGesturePillsTuck();
  }

  /// A finger on revealed pills keeps them; lifting it starts the wait again.
  void holdGesturePills(bool held) {
    if (!state.gesturePillsRevealed) return;
    _gesturePillsTuckTimer?.cancel();
    _gesturePillsTuckTimer = null;
    if (!held) _scheduleGesturePillsTuck();
  }

  void _scheduleGesturePillsTuck() {
    _gesturePillsTuckTimer?.cancel();
    _gesturePillsTuckTimer = Timer(
      ReferenceShellController._gesturePillsRevealTime,
      () {
        _gesturePillsTuckTimer = null;
        if (state.gesturePillsRevealed) {
          state = state.copyWith(gesturePillsRevealed: false);
        }
      },
    );
  }

  void setOskShortcuts(bool shown) {
    if (state.oskShortcuts == shown) {
      return;
    }
    state = state.copyWith(oskShortcuts: shown);
  }

  void startEdgePanelDrag() {
    _edgePanelDismissalSerial = _lastTextInput?.active == true
        ? _lastTextInput!.activationSerial
        : null;
    final initialProgress = state.edgePanelVisible ? 1.0 : _edgePanelDrag.value;
    _edgePanelDragStartedOpen = initialProgress >= 1.0;
    _edgePanelDragMoved = false;
    _edgePanelDrag.value = initialProgress;
    state = state.copyWith(
      edgePanelDragged: initialProgress > 0.0,
      edgePanelVisible: state.edgePanelVisible,
      edgePanelDragActive: true,
    );
  }

  void updateEdgePanelDrag(Offset delta) {
    if (delta == Offset.zero) {
      return;
    }

    _edgePanelDragMoved = true;
    const distance = ReferenceShellMetrics.edgePanelDragDistance;
    final current = state.edgePanelVisible
        ? distance
        : _edgePanelDrag.value * distance;
    final dy = (current - delta.dy).clamp(0.0, distance).toDouble();
    if (dy == current && !state.edgePanelVisible) {
      return;
    }

    _edgePanelDrag.value = dy / distance;
    // The shell state changes only when the drag takes over or crosses
    // closed, never on every frame of it.
    final dragged = dy > 0.0;
    final shell = state;
    if (shell.edgePanelVisible ||
        shell.edgePanelDragged != dragged ||
        !shell.edgePanelDragActive ||
        shell.edgePanelScrollActive ||
        shell.overviewVisible ||
        shell.gesture != GestureDragPhase.idle ||
        shell.quickSettingsVisible ||
        shell.quickSettingsDragged ||
        shell.quickSettingsDragActive) {
      state = shell.copyWith(
        edgePanelVisible: false,
        edgePanelDragged: dragged,
        edgePanelDragActive: true,
        edgePanelScrollActive: false,
        overviewVisible: false,
        gesture: GestureDragPhase.idle,
        quickSettingsVisible: false,
        quickSettingsDragged: false,
        quickSettingsDragActive: false,
      );
    }
  }

  void endEdgePanelDrag(double velocity) {
    final drag = state.edgePanelVisible && !_edgePanelDragMoved
        ? ReferenceShellMetrics.edgePanelDragDistance
        : _edgePanelDrag.value * ReferenceShellMetrics.edgePanelDragDistance;
    final flickOpen =
        velocity <= -ReferenceShellController._edgePanelFlickVelocity;
    final flickClose =
        velocity >= ReferenceShellController._edgePanelFlickVelocity;
    final shouldOpen =
        !flickClose &&
        (flickOpen ||
            (_edgePanelDragStartedOpen
                ? !_edgePanelDragMoved ||
                      ReferenceShellMetrics.edgePanelDragDistance - drag <
                          ReferenceShellMetrics.edgePanelOpenDistance
                : drag >= ReferenceShellMetrics.edgePanelOpenDistance));
    // Only a completed user dismissal sends feedback. Automatic hides and
    // animation frames must not ask the application to dismiss another editor.
    if (!shouldOpen &&
        _edgePanelDragStartedOpen &&
        _edgePanelDismissalSerial != null) {
      _dismissKeyboard(_edgePanelDismissalSerial!);
    }
    _edgePanelDismissalSerial = null;
    _edgePanelDragStartedOpen = false;
    _edgePanelDragMoved = false;
    if (shouldOpen) {
      openEdgePanel();
    } else {
      closeEdgePanel();
    }
  }

  Offset _visualGestureDrag(Offset rawDrag) {
    return switch (_gestureAxis) {
      _GestureAxis.horizontal => Offset(
        (rawDrag.dx - _gestureLockOrigin.dx)
            .clamp(
              -ReferenceShellController._gestureHorizontalVisualDistance,
              ReferenceShellController._gestureHorizontalVisualDistance,
            )
            .toDouble(),
        0.0,
      ),
      _GestureAxis.vertical => Offset(
        0.0,
        rawDrag.dy
            .clamp(
              -ReferenceShellController._gestureVisualDistance,
              ReferenceShellController._gestureVisualDistance,
            )
            .toDouble(),
      ),
      _GestureAxis.undecided => Offset.zero,
    };
  }

  void _lockGestureAxis() {
    if (_gestureAxis != _GestureAxis.undecided) {
      return;
    }

    if (state.overviewVisible) {
      _gestureAxis = _GestureAxis.vertical;
      return;
    }

    final dx = _rawGestureDrag.dx.abs();
    final dy = _rawGestureDrag.dy.abs();
    if (dx < ReferenceShellController._gestureAxisLockDistance &&
        dy < ReferenceShellController._gestureAxisLockDistance) {
      return;
    }

    if (dx > dy * ReferenceShellController._gestureAxisLockRatio) {
      _gestureAxis = _GestureAxis.horizontal;
      _gestureLockOrigin = _rawGestureDrag;
    } else if (dy > dx * ReferenceShellController._gestureAxisLockRatio) {
      _gestureAxis = _GestureAxis.vertical;
    }
  }
}

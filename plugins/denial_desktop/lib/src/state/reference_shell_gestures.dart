part of 'reference_shell_controller.dart';

extension ReferenceShellGestures on ReferenceShellController {
  /// Lets go of the row of apps, continuing [velocity] in logical pixels per
  /// second, rightward positive. A flick goes on to the next app in its
  /// direction; a slower release goes to the app it was pulled toward far
  /// enough, or back. The app it settles on comes to the front at once.
  void releaseRow(double velocity) {
    final geometry = _deck.geometry;
    final row = _deck.row;
    final holding = _hold == _DeckHold.row;
    // The row is let go below. A lift the swipe began with, before it
    // turned into a sideways flick, falls back with the gesture's end.
    if (holding) _hold = _DeckHold.none;
    if (_deck.length == 0 || geometry.isEmpty) {
      resetGestureDrag();
      return;
    }
    if (!holding) _takeRowEnds();
    final start = (holding ? row.grabbedAt : row.target).roundToDouble();
    final position = row.value;
    final rate = geometry.rowDelta(velocity, _deck.open.value);
    var target = velocity.abs() > ReferenceShellController._switchFlickVelocity
        ? (rate > 0
              ? position.floorToDouble() + 1
              : position.ceilToDouble() - 1)
        : (geometry.rowTravel(position - start, _deck.open.value)).abs() >
              ReferenceShellController._switchDistance
        ? start + (position - start).sign
        : start;
    target = target.clamp(_rowLow, _rowHigh);
    row.settle(target, ShellSprings.appStrip, velocity: rate);
    resetGestureDrag();
    _showRowApp(target.round());
  }

  /// The finger takes the deck where it is, along the axis it moves on: a
  /// lift takes how far recents is open, a sideways swipe the row.
  void _takeDeck() {
    final current = state;
    if (current.launchTransitionActive ||
        current.overviewVisible ||
        current.lockLayerVisible ||
        _deck.geometry.isEmpty) {
      return;
    }
    final fromApp = current.foregroundWindow != null;
    final lift = _gestureAxis == _GestureAxis.vertical;
    _finishNearRest();
    if (!fromApp) _takeFromHome(lift: lift);
    if (lift) {
      _holdFromApp = fromApp;
      _liftCaught = _deck.presenting.value;
      if (fromApp && !_deck.presenting.value) {
        // A lift takes the apps in the order they were last used, not in
        // a quick switch's; the others wait aside until recents arms.
        _releaseAppSwitchOrder();
        _deck.attached.jump(0);
      }
      if (!fromApp && !_deck.presenting.value) _deck.enterFromHome();
      // From home the finger slides recents in, or catches it sliding out;
      // otherwise it shrinks the apps into recents.
      if (!fromApp && _deck.homeward.value > 0) {
        _deck.homeward.grab();
        _hold = _DeckHold.homeward;
      } else {
        _deck.open.grab();
        _hold = _DeckHold.open;
      }
    } else if (_deck.length > 0) {
      _deck.attached.settle(1, ShellSprings.appStrip);
      _deck.row.grab();
      _takeRowEnds();
      _hold = _DeckHold.row;
    }
  }

  /// A motion that looks finished is: a new gesture starts from rest, with
  /// the apps in the order they were last used.
  void _finishNearRest() {
    if (_deck.presenting.value && _deck.nearRest) _deck.finish();
  }

  /// The lift has pulled far enough to open recents on release: the other
  /// apps come in beside the lifted one, and leave again if it drops back.
  void armRecents(bool armed) {
    if (_hold != _DeckHold.open || !_holdFromApp) return;
    _deck.attached.settle(armed ? 1 : 0, ShellSprings.appStrip);
  }

  /// Home takes the deck back from an app still flying into its icon, or a
  /// sideways swipe takes it from recents leaving for home: the flight ends
  /// where it is, and the deck starts over from home. A lift catches
  /// leaving recents and brings it back.
  void _takeFromHome({required bool lift}) {
    final leaving = _deck.homeward.target == 1;
    final flew = _deck.flying != null || _deck.hidden != null;
    if (!flew && (lift || !leaving)) return;
    _deck.recallFlight();
    // At rest the deck lays itself out on home again.
    _deck.finish();
  }

  /// One app either way from where the row was, and home past the newest
  /// app only from home.
  void _takeRowEnds() {
    final start = _deck.row.target.roundToDouble();
    if (state.foregroundWindow == null) _deck.homeInRow = true;
    final last = _deck.homeInRow ? _deck.length.toDouble() : _deck.length - 1.0;
    _rowLow = math.max(0.0, start - 1);
    _rowHigh = math.max(_rowLow, math.min(last, start + 1));
  }

  void _moveDeck(Offset visualDrag) {
    final geometry = _deck.geometry;
    switch (_hold) {
      case _DeckHold.none:
        return;
      case _DeckHold.open:
        final lift =
            -visualDrag.dy / geometry.liftTravel(fromApp: _holdFromApp);
        _deck.open.hold((_deck.open.grabbedAt + lift).clamp(0.0, 1.0));
      case _DeckHold.homeward:
        final lift = -visualDrag.dy / geometry.liftTravel(fromApp: false);
        _deck.homeward.hold((_deck.homeward.grabbedAt - lift).clamp(0.0, 1.0));
      case _DeckHold.row:
        final open = _deck.open.value;
        final position =
            _deck.row.grabbedAt + geometry.rowDelta(visualDrag.dx, open);
        _deck.row.hold(_stretchRow(position, geometry.strideAt(open)));
    }
  }

  /// Past its ends the row stretches elastically: ever smaller steps toward
  /// one more screen width.
  double _stretchRow(double position, double stride) {
    final edge = position.clamp(_rowLow, _rowHigh).toDouble();
    final past = (position - edge) * stride;
    final extent = _deck.geometry.size.width;
    if (past == 0 || extent <= 0 || stride <= 0) return edge;
    const resistance = 0.55;
    final stretch = 1 - 1 / (past.abs() * resistance / extent + 1);
    return edge + past.sign * stretch * extent / stride;
  }

  /// Progress per second toward recents for a finger released at
  /// [velocity], in logical pixels per second, negative upward.
  double _openRate(double velocity) {
    final fromApp = switch (_hold) {
      _DeckHold.open => _holdFromApp,
      _DeckHold.homeward => false,
      _ => state.foregroundWindow != null,
    };
    return (-velocity / _deck.geometry.liftTravel(fromApp: fromApp)).clamp(
      -6.0,
      6.0,
    );
  }

  /// The row heads for the app at [index], or home one past the newest app:
  /// it comes to the front now, while the row is still on its way.
  void _showRowApp(int index) {
    final id = index >= 0 && index < _deck.length ? _deck.order[index] : null;
    if (id == state.deckAppOf(state.foregroundObjectId)) return;
    if (id == null) {
      state = state.copyWith(clearForegroundObjectId: true);
      return;
    }
    final window = state.deckFocusOf(id);
    if (window == null) return;
    _backgroundLaunchAppIds.remove(
      AppLaunchRequest.normalizeAppId(window.appId),
    );
    final order = _deck.order;
    final open = state.deckAppsByObjectId;
    state = state.copyWith(
      // Raising each app the row reaches must not reorder the row.
      appSwitchOrder:
          order.length == open.length && order.every(open.containsKey)
          ? order
          : null,
      foregroundObjectId: window.objectId,
      clearLaunchingObjectId: true,
    );
    _holdAppSwitchOrder();
    _restorePartner(window);
    _platform.focusWindow(window);
  }

  /// The deck at rest: the row is the frozen switch order while it lasts,
  /// else the stacking order, and the screen is on the app in front, or on
  /// home past the newest app.
  void _arrangeDeck() {
    if (_providers.read(effectiveShellPresentationProvider) !=
            ReferenceShellProfile.mobile ||
        _deck.presenting.value) {
      return;
    }
    final current = state;
    final open = current.deckAppsByObjectId;
    final source =
        _appSwitchOrderMatchesOpenApps(current) &&
            current.appSwitchOrder.isNotEmpty
        ? current.appSwitchOrder
        : _recencyOrder();
    final order = [
      for (final id in source)
        if (open.containsKey(id) && !_dismissedIds.contains(id)) id,
    ];
    final front = order.indexOf(
      current.deckAppOf(current.foregroundObjectId) ?? -1,
    );
    _deck.arrange(order, rowAt: (front < 0 ? order.length : front).toDouble());
  }

  /// The row while the deck presents: its own order, without the apps that
  /// closed, and new apps at the end.
  List<int> _presentedOrder([ReferenceShellState? target]) {
    final current = target ?? state;
    final open = current.deckAppsByObjectId;
    final kept = [
      for (final id in _deck.order)
        if (open.containsKey(id) && !_dismissedIds.contains(id)) id,
    ];
    return [
      ...kept,
      for (final window in current.deckApps)
        if (!kept.contains(window.objectId) &&
            !_dismissedIds.contains(window.objectId))
          window.objectId,
    ];
  }

  void _deckPresentingChanged() {
    if (_deck.presenting.value) return;
    _arrangeDeck();
  }

  /// Keeps the frozen order while switches follow one another. Input to the
  /// app does not pass through the shell, so only a quiet period ends the
  /// sequence; the current app then counts as the most recent.
  void _holdAppSwitchOrder() {
    _appSwitchOrderTimer?.cancel();
    final generation = _buildGeneration;
    _appSwitchOrderTimer = Timer(
      ReferenceShellController._appSwitchOrderHold,
      () {
        _appSwitchOrderTimer = null;
        if (!_active(generation)) return;
        // A swipe in progress keeps the order its target came from.
        if (state.gesture != GestureDragPhase.idle ||
            _hold != _DeckHold.none ||
            _deck.presenting.value) {
          _holdAppSwitchOrder();
        } else {
          _releaseAppSwitchOrder();
        }
      },
    );
  }

  void _releaseAppSwitchOrder() {
    _appSwitchOrderTimer?.cancel();
    _appSwitchOrderTimer = null;
    if (state.appSwitchOrder.isNotEmpty) {
      state = state.copyWith(appSwitchOrder: const <int>[]);
    }
  }

  bool _appSwitchOrderMatchesOpenApps([ReferenceShellState? target]) {
    final current = target ?? state;
    final order = current.appSwitchOrder;
    final open = current.deckAppsByObjectId;
    return order.length == open.length && order.every(open.containsKey);
  }

  void completeLaunchTransition(int requestId, int objectId) {
    if (state.launchRequest?.requestId != requestId ||
        state.launchingObjectId != objectId) {
      return;
    }

    _launchRequestTimer?.cancel();
    _launchRequestTimer = null;
    state = state.copyWith(
      clearLaunchRequest: true,
      clearLaunchingObjectId: true,
    );
  }

  void updateGestureDrag(Offset delta) {
    if (delta == Offset.zero) {
      return;
    }

    _rawGestureDrag += delta;
    final undecided = _gestureAxis == _GestureAxis.undecided;
    _lockGestureAxis();
    if (undecided && _gestureAxis != _GestureAxis.undecided) _takeDeck();
    final visual = _visualGestureDrag(_rawGestureDrag);
    _moveDeck(visual);
    _moveGesture(visual);
  }

  /// Ends the bottom gesture without a decision: whatever its finger holds
  /// returns, continuing [releaseVelocity] (logical pixels per second).
  void resetGestureDrag({double releaseVelocity = 0}) {
    _gestureReleaseVelocity = releaseVelocity;
    _endFingerGesture(releaseVelocity: releaseVelocity);
    _moveGesture(Offset.zero);
  }

  /// Forgets the finger. A lift it still holds closes back into the app, a
  /// row it holds settles back on the app it came from. This is the only
  /// place a hold ends: whatever the gesture became, nothing stays held.
  void _endFingerGesture({double releaseVelocity = 0}) {
    switch (_hold) {
      case _DeckHold.none:
        break;
      case _DeckHold.open:
        final rate = _openRate(releaseVelocity);
        _deck.open.settle(
          0,
          ShellSprings.recentsClose,
          velocity: rate < 0 ? rate : 0,
        );
      case _DeckHold.homeward:
        final rate = _openRate(releaseVelocity);
        _deck.homeward.settle(
          1,
          ShellSprings.recentsClose,
          velocity: rate < 0 ? -rate : 0,
        );
      case _DeckHold.row:
        _deck.row.settle(
          _deck.row.grabbedAt.roundToDouble(),
          ShellSprings.appStrip,
        );
    }
    _hold = _DeckHold.none;
    _rawGestureDrag = Offset.zero;
    _gestureLockOrigin = Offset.zero;
    _gestureAxis = _GestureAxis.undecided;
  }

  /// Commits a phase change to the state before moving the layers, so a
  /// layer that a new phase mounts starts from the new drag.
  void _moveGesture(Offset visualDrag) {
    final phase = GestureDragPhase.of(visualDrag);
    if (phase != state.gesture) {
      state = state.copyWith(gesture: phase);
    }
    _gestureDrag.value = visualDrag;
  }
}

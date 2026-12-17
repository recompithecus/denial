part of 'shell_osk_panel.dart';

class _Touch {
  _Touch(this.key, this.position);

  OskPlacedKey key;
  Offset position;
  final Stopwatch held = Stopwatch()..start();

  /// The key already acted; lifting the finger only releases it.
  bool done = false;

  /// A repeating key (such as Backspace) has fired at least one repeat while held.
  bool repeated = false;
  Timer? longPress;

  /// Accented letters a long press opened, and the one under the finger.
  List<String>? accents;
  int accent = 0;

  /// The cluster presets a long press on the switch listed; [accent] is
  /// the one under the finger.
  List<ShellOskClusterPreset>? presets;

  /// Where the finger went and when, while it may still swipe.
  List<({Offset position, Duration time})>? path;

  /// The finger swipes: it types no key, and its path is the word.
  bool swiping = false;

  /// The key under a swiping finger.
  OskKeySpec? swipeKey;
}

/// Touches, called by the recognizer.
extension _OskTouches on _ShellOskPanelState {
  void _pressSuper(int pointer) {
    final wasHeld = _superHolders.isNotEmpty;
    _superHolders.add(pointer);
    if (!wasHeld) {
      widget.onSuperChanged?.call(true);
      _rebuild(() {});
    }
  }

  void _releaseSuper(int pointer) {
    if (!_superHolders.remove(pointer)) return;
    if (_superHolders.isEmpty) {
      widget.onSuperChanged?.call(false);
      if (mounted) _rebuild(() {});
    }
  }

  void _releaseAllSuper() {
    if (_superHolders.isEmpty) return;
    _superHolders.clear();
    widget.onSuperChanged?.call(false);
  }

  bool _touchDown(int pointer, Offset position, Duration time) {
    final key = _geometry?.keyAt(position);
    if (!_visible || key == null) return false;
    // A swipe is one finger's.
    if (_touches.values.any((touch) => touch.swiping)) return false;
    final swipes =
        _touches.isEmpty &&
        _swipes &&
        key.spec.isLetter &&
        !_ctrlArmed &&
        !_altArmed &&
        !_superHeld;
    // A finger that lands commits the keys still held: fast typists touch
    // the next key before lifting the last.
    for (final MapEntry(key: other, value: touch)
        in _touches.entries.toList()) {
      if (!touch.done && touch.key.spec.rollsOver) {
        _recognizer.claim(other);
        touch.done = true;
        touch.longPress?.cancel();
        _commit(touch.key.spec, touch: touch);
      }
    }
    for (final touch in _touches.values) {
      touch.path = null;
    }
    final touch = _Touch(key, position);
    if (swipes) touch.path = [(position: position, time: time)];
    _touches[pointer] = touch;
    widget.onKeyDown?.call();
    _pressed.press(key.spec);
    _popup.value = widget.showKeyPopup && key.spec.showsPopup
        ? _Bubble(key)
        : null;
    if (!_superHeld && _accentsFor(key.spec).isNotEmpty) {
      touch.longPress = Timer(_longPress, () => _openAccents(touch));
    }
    final control = key.spec.control;
    if (control != null && key.spec.repeats) {
      touch.done = true;
      // A key with Ctrl, Alt, or Super acts once.
      final repeat = !_ctrlArmed && !_altArmed && !_superHeld;
      _handleControl(control, key.spec);
      if (repeat) {
        _repeat?.cancel();
        _repeat = Timer(_repeatDelay, () {
          touch.repeated = true;
          _handleControl(control, key.spec);
          _repeat = Timer.periodic(_repeatInterval, (_) {
            touch.repeated = true;
            _handleControl(control, key.spec);
          });
        });
      }
      return true;
    }
    switch (control) {
      case OskControl.shift:
        touch.done = true;
        _tapShift(time);
      case OskControl.ctrl || OskControl.alt:
        touch.done = true;
        _handleControl(control!, key.spec);
      case OskControl.superKey:
        touch.done = true;
        _pressSuper(pointer);
      case OskControl.symbols:
        touch.longPress = Timer(_longPress, () => _armCtrl(touch));
      case OskControl.clusterSwitch:
        touch.longPress = Timer(_longPress, () => _openPresets(touch));
      default:
        break;
    }
    return true;
  }

  void _touchMove(int pointer, Offset position, Duration time) {
    final touch = _touches[pointer];
    final geometry = _geometry;
    if (touch == null || geometry == null) return;
    final path = touch.path;
    if (path != null && path.length < _swipeSamples) {
      path.add((position: position, time: time));
    }
    if (touch.swiping) {
      _trail.add(position);
      final under = geometry.keyAt(position)?.spec;
      if (under != null && under != touch.swipeKey) {
        touch.swipeKey = under;
        // Only a letter is part of the word.
        if (under.isLetter) widget.onSwipeKey?.call();
      }
      return;
    }
    if (touch.done) return;
    if (path != null &&
        touch.accents == null &&
        (position - path.first.position).distance >=
            geometry.pitch * _swipeStart) {
      _startSwipe(touch);
      return;
    }
    final accents = touch.accents;
    final presets = touch.presets;
    if (accents != null || presets != null) {
      final bubble = _popup.value;
      if (bubble == null) return;
      final index = _bubbleShape(
        bubble,
        width: geometry.size.width,
        refined: _refined,
        inset: _capInset,
      ).choiceAt(position);
      if (index != touch.accent) {
        touch.accent = index;
        _popup.value = bubble.choose(index);
      }
      return;
    }
    // The switch keeps its finger for its list.
    if (touch.key.spec.control == OskControl.clusterSwitch) return;
    touch.position = position;
    if (touch.key.hit.inflate(geometry.slideMargin).contains(position)) return;
    final next = geometry.keyAt(position);
    if (next == null || next.spec == touch.key.spec) return;
    // The finger slid to another key: it types that one instead.
    touch.longPress?.cancel();
    touch.longPress = null;
    _pressed.lift(touch.key.spec, heldFor: _PressedKeys.minimum);
    touch.key = next;
    _pressed.press(next.spec);
    _popup.value = widget.showKeyPopup && next.spec.showsPopup
        ? _Bubble(next)
        : null;
    if (_accentsFor(next.spec).isNotEmpty) {
      touch.longPress = Timer(_longPress, () => _openAccents(touch));
    }
  }

  void _openAccents(_Touch touch) {
    touch.longPress = null;
    final accents = _accentsFor(touch.key.spec);
    if (touch.done || accents.isEmpty) return;
    touch.accents = accents;
    touch.accent = 0;
    (widget.onLongPress ?? widget.onKeyDown)?.call();
    _popup.value = _Bubble(touch.key, accents, 0);
  }

  /// The presets by name over the switch, the active one under the
  /// finger: a slide picks another, and lifting the finger takes it.
  void _openPresets(_Touch touch) {
    touch.longPress = null;
    if (touch.done) return;
    const presets = ShellOskClusterPreset.values;
    touch.presets = presets;
    touch.accent = presets.indexOf(widget.clusterPreset);
    touch.path = null;
    (widget.onLongPress ?? widget.onKeyDown)?.call();
    _popup.value = _Bubble.list(touch.key, [
      for (final preset in presets) oskClusterPresetName(preset),
    ], touch.accent);
  }

  void _touchUp(int pointer) {
    final touch = _touches.remove(pointer);
    if (touch == null) return;
    if (touch.swiping) {
      _trail.end();
      widget.onKeyDown?.call();
      _sendSwipe(touch.path!);
    } else if (touch.presets case final presets?) {
      final preset = presets[touch.accent];
      if (preset != widget.clusterPreset) {
        widget.onKeyDown?.call();
        _switchPreset(
          preset,
          touch.accent > presets.indexOf(widget.clusterPreset) ? 1 : -1,
        );
      }
    } else if (!touch.done) {
      _commit(touch.key.spec, touch: touch);
    } else if (touch.repeated) {
      widget.onKeyDown?.call();
    }
    _release(touch, pointer: pointer);
  }

  void _touchCancel(int pointer) {
    final touch = _touches.remove(pointer);
    if (touch == null) return;
    if (touch.swiping) _trail.end();
    _release(touch, pointer: pointer);
  }

  void _release(_Touch touch, {required int pointer}) {
    touch.longPress?.cancel();
    if (touch.key.spec.control == OskControl.superKey) {
      _releaseSuper(pointer);
    }
    if (touch.key.spec.repeats) {
      _repeat?.cancel();
      _repeat = null;
    }
    _pressed.lift(touch.key.spec, heldFor: touch.held.elapsed);
    if (_popup.value?.placed.spec == touch.key.spec) _popup.value = null;
  }

  void _releaseAll() {
    for (final touch in _touches.values) {
      touch.longPress?.cancel();
    }
    _touches.clear();
    _releaseAllSuper();
    _repeat?.cancel();
    _repeat = null;
    _pressed.clear();
    _popup.value = null;
    _trail.clear();
  }
}

/// Takes the panel's touches in the gesture arena. A key types only once
/// this recognizer owns its touch, so a gesture above the panel that wins
/// first cancels the key instead of typing it.
class _OskTouchRecognizer extends OneSequenceGestureRecognizer {
  _OskTouchRecognizer(this._panel) : super(debugOwner: _panel);

  final _ShellOskPanelState _panel;

  void claim(int pointer) =>
      resolvePointer(pointer, GestureDisposition.accepted);

  @override
  void handleEvent(PointerEvent event) {
    switch (event) {
      case PointerDownEvent():
        if (!_panel._touchDown(
          event.pointer,
          event.localPosition,
          event.timeStamp,
        )) {
          resolvePointer(event.pointer, GestureDisposition.rejected);
        }
      case PointerMoveEvent():
        _panel._touchMove(event.pointer, event.localPosition, event.timeStamp);
      case PointerUpEvent():
        claim(event.pointer);
        _panel._touchUp(event.pointer);
      case PointerCancelEvent():
        resolvePointer(event.pointer, GestureDisposition.rejected);
        _panel._touchCancel(event.pointer);
      default:
        break;
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void rejectGesture(int pointer) {
    _panel._touchCancel(pointer);
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'keyboard keys';
}

/// Keys under a finger, and keys just released that stay lit a moment so
/// a quick tap still shows.
class _PressedKeys {
  static const minimum = Duration(milliseconds: 90);

  final _held = <OskKeySpec, int>{};
  final _lingering = <OskKeySpec, Timer>{};
  final _notifiers = <OskKeySpec, ValueNotifier<bool>>{};

  bool contains(OskKeySpec spec) =>
      _held.containsKey(spec) || _lingering.containsKey(spec);

  ValueListenable<bool> listenableFor(OskKeySpec spec) =>
      _notifiers.putIfAbsent(spec, () => ValueNotifier<bool>(contains(spec)));

  void press(OskKeySpec spec) {
    _lingering.remove(spec)?.cancel();
    _held.update(spec, (count) => count + 1, ifAbsent: () => 1);
    _notifiers[spec]?.value = true;
  }

  void lift(OskKeySpec spec, {required Duration heldFor}) {
    final count = _held[spec];
    if (count == null) return;
    if (count > 1) {
      _held[spec] = count - 1;
      return;
    }
    _held.remove(spec);
    final remaining = minimum - heldFor;
    if (remaining > Duration.zero) {
      _lingering[spec] = Timer(remaining, () {
        _lingering.remove(spec);
        _notifiers[spec]?.value = _held.containsKey(spec);
      });
    } else {
      _notifiers[spec]?.value = false;
    }
  }

  void clear() {
    if (_held.isEmpty && _lingering.isEmpty) return;
    for (final timer in _lingering.values) {
      timer.cancel();
    }
    _lingering.clear();
    _held.clear();
    // Reset in place without disposing: the mobile sheet stays mounted while
    // hidden and reuses these notifiers when shown again.
    for (final notifier in _notifiers.values) {
      notifier.value = false;
    }
  }

  void dispose() {
    for (final timer in _lingering.values) {
      timer.cancel();
    }
    _lingering.clear();
    _held.clear();
    for (final notifier in _notifiers.values) {
      notifier.dispose();
    }
    _notifiers.clear();
  }
}

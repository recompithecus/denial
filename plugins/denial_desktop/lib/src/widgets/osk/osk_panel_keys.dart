part of 'shell_osk_panel.dart';

/// What each key does.
extension _OskKeyActions on _ShellOskPanelState {
  /// Applies [change], then automatic capitals, and rebuilds only when
  /// the keys look different.
  /// A correction survives only until the next action.
  void _update(VoidCallback change) {
    final before = (_layer, _shift, _ctrlArmed, _altArmed);
    final undo = _undo;
    final swiped = _swiped;
    final autoSpace = _autoSpace;
    change();
    if (identical(_undo, undo)) _undo = null;
    if (identical(_swiped, swiped)) _swiped = null;
    if (_autoSpace && autoSpace) _autoSpace = false;
    _pendingSwipeSerial = null;
    _updateAutoShift();
    _wordChanged();
    if ((_layer, _shift, _ctrlArmed, _altArmed) != before) _rebuild(() {});
  }

  void _commit(OskKeySpec spec, {_Touch? touch}) {
    final control = spec.control;
    if (control != null) {
      _handleControl(control, spec);
      return;
    }
    final capital = _shift != OskShift.off;
    final named = _ctrlArmed || _altArmed || _superHeld
        ? spec.namedKey(capital: capital)
        : null;
    if (named != null) {
      _sendCursorKey(_modifiedKey(named));
      return;
    }
    final accent = touch == null ? null : touch.accents?[touch.accent];
    final text = accent == null
        ? spec.outputText(capital: capital)
        : capital
        ? accent.toUpperCase()
        : accent;
    if (text.isNotEmpty &&
        _punctuation.contains(text) &&
        _autoSpace &&
        _typed.endsWith(' ')) {
      _noteOskEdit();
      widget.onKey?.call(ShellOskKeyIntent.replace(' ', text));
      _update(() {
        _replaceTyped(' ', text);
      });
      return;
    }
    if (text.isNotEmpty && _separators.contains(text)) {
      _sendSeparator(ShellOskKeyIntent.text(text), text);
      return;
    }
    _noteOskEdit();
    widget.onKey?.call(ShellOskKeyIntent.text(text));
    _update(() {
      if (_isWordCharacter(text)) {
        if (_word.isEmpty) {
          _wordManualCapital = capital && !_shiftAutomatic;
        }
        _wordTouches.add(
          touch == null || !spec.isLetter ? _unknownTouch : _touchOffset(touch),
        );
      }
      _remember(text);
      if (_shift == OskShift.once && spec.isLetter) {
        _shift = OskShift.off;
        _shiftAutomatic = false;
      }
    });
  }

  /// A space, newline or punctuation mark, after correcting the word
  /// before it.
  void _sendSeparator(
    ShellOskKeyIntent intent,
    String text, {
    OskLayer? nextLayer,
  }) {
    _noteOskEdit();
    _update(() {
      final correction = _correctWord(text);
      if (correction == null) {
        widget.onKey?.call(intent);
        _remember(text);
      } else {
        _undo = correction;
      }
      if (nextLayer != null && nextLayer != _layer) {
        _layer = nextLayer;
        _shift = OskShift.off;
        _shiftAutomatic = false;
      }
    });
  }

  void _handleControl(OskControl control, [OskKeySpec? spec]) {
    switch (control) {
      case OskControl.shift:
        _tapShift(null);
      case OskControl.symbols when _ctrlArmed && _ctrlOnSymbols:
        _toggleModifier(OskControl.ctrl);
      case OskControl.symbols:
        _setLayer(OskLayer.numbers);
      case OskControl.extraSymbols:
        _setLayer(OskLayer.symbols);
      case OskControl.letters:
        _setLayer(OskLayer.letters);
      case OskControl.space:
        _sendTyped(const ShellOskKeyIntent.space(), ' ');
      case OskControl.backspace:
        _backspace();
      case OskControl.enter:
        _sendTyped(const ShellOskKeyIntent.enter(), '\n');
      case OskControl.ctrl || OskControl.alt:
        _toggleModifier(control);
      case OskControl.superKey:
        widget.onSuperChanged?.call(true);
        widget.onSuperChanged?.call(false);
      case OskControl.escape:
        _sendCursorKey(_modifiedKey('Escape'));
      case OskControl.tab:
        _sendCursorKey(_modifiedKey('Tab'));
      case OskControl.deleteKey:
        _sendCursorKey(_modifiedKey('Delete'));
      case OskControl.homeKey:
        _sendCursorKey(_modifiedKey('Home'));
      case OskControl.endKey:
        _sendCursorKey(_modifiedKey('End'));
      case OskControl.pageUpKey:
        _sendCursorKey(_modifiedKey('PageUp'));
      case OskControl.pageDownKey:
        _sendCursorKey(_modifiedKey('PageDown'));
      case OskControl.functionKey:
        final name = spec?.value;
        if (name != null) _sendCursorKey(_modifiedKey(name));
      case OskControl.arrowUp:
        _sendCursorKey(_modifiedKey('Up'));
      case OskControl.arrowDown:
        _sendCursorKey(_modifiedKey('Down'));
      case OskControl.arrowLeft:
        _sendCursorKey(_modifiedKey('Left'));
      case OskControl.arrowRight:
        _sendCursorKey(_modifiedKey('Right'));
      case OskControl.language:
        _onNextLayout?.call();
      case OskControl.clusterSwitch:
        _switchPreset(widget.clusterPreset.next, 1);
      case OskControl.cut:
        _sendCursorKey(const ShellOskKeyIntent.key('x', ctrl: true));
      case OskControl.copy:
        _sendCursorKey(const ShellOskKeyIntent.key('c', ctrl: true));
      case OskControl.paste:
        _sendCursorKey(const ShellOskKeyIntent.key('v', ctrl: true));
      case OskControl.undo:
        _sendCursorKey(const ShellOskKeyIntent.key('z', ctrl: true));
      case OskControl.redo:
        // A capital is the letter with Shift: Ctrl+Shift+Z.
        _sendCursorKey(const ShellOskKeyIntent.key('Z', ctrl: true));
      case OskControl.selectAll:
        _sendCursorKey(const ShellOskKeyIntent.key('a', ctrl: true));
    }
  }

  ShellOskKeyIntent _modifiedKey(String key) =>
      ShellOskKeyIntent.key(key, ctrl: _ctrlArmed, alt: _altArmed);

  /// Ctrl or Alt holds for the next key, or lets go. Shift starts over: a
  /// capital typed after it is Shift with the modifier.
  void _toggleModifier(OskControl control) {
    _rebuild(() {
      if (control == OskControl.ctrl) {
        _ctrlArmed = !_ctrlArmed;
      } else {
        _altArmed = !_altArmed;
      }
      _shift = OskShift.off;
      _shiftAutomatic = false;
    });
  }

  void _tapShift(Duration? time) {
    final last = _lastShiftDown;
    final quick = time != null && last != null && time - last < _shiftDoubleTap;
    _lastShiftDown = time;
    _rebuild(() {
      _shiftAutomatic = false;
      _shift = switch (_shift) {
        OskShift.off => quick ? OskShift.locked : OskShift.once,
        OskShift.once => quick ? OskShift.locked : OskShift.off,
        OskShift.locked => OskShift.off,
      };
    });
  }

  void _backspace() {
    if (_ctrlArmed || _altArmed || _superHeld) {
      _sendCursorKey(
        ShellOskKeyIntent.backspace(ctrl: _ctrlArmed, alt: _altArmed),
      );
      return;
    }
    final swiped = _swiped;
    if (swiped != null) {
      final full = swiped.prefix + swiped.word;
      _noteOskEdit();
      widget.onKey?.call(ShellOskKeyIntent.replace(full, ''));
      _update(() {
        _replaceTyped(full, '');
        _strip.value = const _StripSuggestions.empty();
      });
      return;
    }
    final undo = _undo;
    if (undo != null) {
      final corrected = undo.correction + undo.separator;
      final typed = undo.typed + undo.separator;
      _rejectedCorrections.add(undo.typed.toLowerCase());
      _noteOskEdit();
      widget.onKey?.call(ShellOskKeyIntent.replace(corrected, typed));
      _update(() => _replaceTyped(corrected, typed));
      return;
    }
    _noteOskEdit();
    widget.onKey?.call(const ShellOskKeyIntent.backspace());
    _update(() {
      if (_typed.isNotEmpty) {
        _typed = _dropLastCodePoint(_typed);
      } else if (!_typedSinceBegin) {
        // Backspace before anything was known in this session deletes
        // pre-existing text before our buffer, unless the editor confirms
        // the field is already empty at its start.
        final input = _input;
        _typedFromStart =
            input != null &&
            input.textBeforeCursor != null &&
            input.textBeforeCursor!.isEmpty &&
            input.textBeforeCursorAtStart;
      }
    });
  }

  /// Asks for the cluster's [preset]; its keys slide in from [direction]'s
  /// side when it comes.
  void _switchPreset(ShellOskClusterPreset preset, int direction) {
    _switchTarget = preset;
    _switchDirection = direction;
    widget.onClusterPreset?.call(preset);
  }

  void _armCtrl(_Touch touch) {
    touch.longPress = null;
    if (touch.done) return;
    touch.done = true;
    (widget.onLongPress ?? widget.onKeyDown)?.call();
    _rebuild(() {
      _ctrlArmed = true;
      _shift = OskShift.off;
      _shiftAutomatic = false;
    });
  }

  void _setLayer(OskLayer layer) {
    _update(() {
      _layer = layer;
      _shift = OskShift.off;
      _shiftAutomatic = false;
    });
  }

  /// Space or Enter: typed text, or a shortcut while Ctrl, Alt, or Super is held.
  void _sendTyped(ShellOskKeyIntent intent, String text) {
    if (_ctrlArmed || _altArmed || _superHeld) {
      _sendCursorKey(
        intent.action == ShellOskKeyAction.space
            ? ShellOskKeyIntent.space(ctrl: _ctrlArmed, alt: _altArmed)
            : ShellOskKeyIntent.enter(ctrl: _ctrlArmed, alt: _altArmed),
      );
      return;
    }
    OskLayer? nextLayer;
    if (intent.action == ShellOskKeyAction.space &&
        _layer != OskLayer.letters) {
      nextLayer = _isNumericEditor ? OskLayer.numbers : OskLayer.letters;
    }
    _sendSeparator(intent, text, nextLayer: nextLayer);
  }

  /// A key after which the panel no longer knows what precedes the cursor.
  void _sendCursorKey(ShellOskKeyIntent intent) {
    _noteOskEdit();
    widget.onKey?.call(intent);
    _update(() {
      _ctrlArmed = false;
      _altArmed = false;
      if (_shift == OskShift.once) {
        _shift = OskShift.off;
        _shiftAutomatic = false;
      }
      _forgetTyped();
    });
  }
}

part of 'shell_osk_panel.dart';

/// The focused editor: what is typed into it, and automatic capitals.
extension _OskEditor on _ShellOskPanelState {
  void _listenCandidates() {
    _candidates.value = widget.inputMethodPanel;
    _candidateSubscription = widget.inputMethodPanels?.listen((panel) {
      final before = _candidates.value;
      _candidates.value = panel;
      if (before.current != panel.current ||
          !listEquals(before.methods, panel.methods)) {
        _rebuild(() {});
      }
    });
  }

  /// fcitx composes the editor: its active input method, when the keyboard
  /// follows fcitx's.
  DenialInputMethod? get _inputMethod {
    if (widget.onInputMethod == null || _input?.inputMethod != true) {
      return null;
    }
    return _candidates.value.currentMethod;
  }

  /// The language key's action: fcitx's next input method while it
  /// composes, else [ShellOskPanel.onNextLayout].
  VoidCallback? get _onNextLayout {
    if (_inputMethod != null) {
      final next = _candidates.value.nextMethod;
      final onInputMethod = widget.onInputMethod;
      if (next == null || onInputMethod == null) return null;
      return () => onInputMethod(next.name);
    }
    return widget.onNextLayout;
  }

  String? get _layoutName {
    final method = _inputMethod;
    if (method != null) return method.label;
    return widget.layoutName;
  }

  void _listenPredictions() {
    _predictionSubscription = widget.predictions?.listen(_handlePrediction);
    // An empty word tells which languages are installed.
    widget.onPredict?.call(
      ShellOskWordRequest(
        serial: ++_predictionSerial,
        word: '',
        touchX: const [],
        touchY: const [],
        manualCapital: false,
      ),
    );
  }

  void _handleInput(DenialTextInputState input) {
    final previous = _input;
    _input = input;
    final begins =
        input.active &&
        (previous == null ||
            !previous.active ||
            previous.activationSerial != input.activationSerial ||
            previous.contentPurpose != input.contentPurpose ||
            previous.contentHint != input.contentHint);
    if (begins) {
      _rebuild(_beginEditor);
    } else if (input.inputMethod != previous?.inputMethod) {
      // An input method takes the field a moment after it opens: drop the
      // sentence capital and suggestions it would turn into other words.
      _rebuild(() {
        _requestedWord = null;
        _prediction = null;
        _strip.value = const _StripSuggestions.empty();
        _updateAutoShift();
      });
    } else {
      final enterChanged =
          input.enterAction != previous?.enterAction ||
          input.active != previous?.active;
      var needsRebuild = enterChanged;
      if (input.active &&
          input.textBeforeCursor != null &&
          (input.textBeforeCursor != previous?.textBeforeCursor ||
              input.textBeforeCursorAtStart !=
                  previous?.textBeforeCursorAtStart)) {
        final before = input.textBeforeCursor!;
        final cleared = before.isEmpty && _typed.isNotEmpty;
        final atEmptyStart =
            before.isEmpty && input.textBeforeCursorAtStart && !_typedFromStart;
        final settled =
            !_lastOskEdit.isRunning || _lastOskEdit.elapsed >= _editorSyncGrace;
        if ((before != _typed && (cleared || settled)) ||
            (before == _typed && atEmptyStart)) {
          final beforeShift = _shift;
          _typed = before;
          _typedFromStart = input.textBeforeCursorAtStart;
          if (before.isNotEmpty) _typedSinceBegin = true;
          _undo = null;
          _swiped = null;
          _autoSpace = false;
          _wordTouches.clear();
          _wordManualCapital = false;
          _updateAutoShift();
          _wordChanged();
          if (_shift != beforeShift) needsRebuild = true;
        }
      }
      if (needsRebuild) _rebuild(() {});
    }
  }

  void _noteOskEdit() {
    _lastOskEdit
      ..reset()
      ..start();
  }

  bool get _isNumericEditor {
    final input = _input;
    return input != null &&
        input.active &&
        _ContentType.numericPurposes.contains(input.contentPurpose);
  }

  DenialTextInputEnterAction get _enterAction {
    final input = _input;
    if (input == null || !input.active || _ctrlArmed || _altArmed) {
      return DenialTextInputEnterAction.standard;
    }
    return input.enterAction;
  }

  void _beginEditor() {
    final input = _input;
    final active = input != null && input.active;
    final before = active ? input.textBeforeCursor : null;
    if (before != null) {
      _typed = before;
      _typedFromStart = input!.textBeforeCursorAtStart;
      _typedSinceBegin = before.isNotEmpty;
    } else {
      _typed = '';
      _typedFromStart = true;
      _typedSinceBegin = false;
    }
    _ctrlArmed = false;
    _altArmed = false;
    _undo = null;
    _swiped = null;
    _autoSpace = false;
    _rejectedCorrections.clear();
    _lastOskEdit
      ..stop()
      ..reset();
    _pendingSwipeSerial = null;
    _wordTouches.clear();
    _wordManualCapital = false;
    _requestedWord = null;
    _prediction = null;
    _strip.value = const _StripSuggestions.empty();
    _layer = _isNumericEditor ? OskLayer.numbers : OskLayer.letters;
    _shiftAutomatic = false;
    _shift = active && input.contentHint & _ContentType.hintUppercase != 0
        ? OskShift.locked
        : OskShift.off;
    _updateAutoShift();
  }

  _AutoCapitals get _autoCapitals {
    final input = _input;
    // An input method composes what the keys spell; a capital changes it.
    if (input == null || !input.active || input.inputMethod) {
      return _AutoCapitals.none;
    }
    final hint = input.contentHint;
    const refused =
        _ContentType.hintLowercase |
        _ContentType.hintHidden |
        _ContentType.hintSensitive;
    if (hint & refused != 0) return _AutoCapitals.none;
    if (hint & _ContentType.hintTitlecase != 0 ||
        input.contentPurpose == _ContentType.purposeName) {
      return _AutoCapitals.words;
    }
    if (hint & _ContentType.hintAutoCapitalization != 0) {
      return _AutoCapitals.sentences;
    }
    // Multiline and Latin are structural/script hints, not a refusal of
    // automatic capitals.
    final meaningful =
        hint & ~(_ContentType.hintMultiline | _ContentType.hintLatin);
    // An editor that states other hints without capitals does not want them.
    if (meaningful != 0 || input.legacy) return _AutoCapitals.none;
    return input.contentPurpose == _ContentType.purposeNormal ||
            input.contentPurpose == _ContentType.purposeAlpha
        ? _AutoCapitals.sentences
        : _AutoCapitals.none;
  }

  bool get _wantsCapital {
    final mode = _autoCapitals;
    if (mode == _AutoCapitals.none || _layer != OskLayer.letters) {
      return false;
    }
    if (_typed.isEmpty) return _typedFromStart;
    final last = _typed[_typed.length - 1];
    if (last == '\n') return true;
    if (last != ' ') return false;
    if (mode == _AutoCapitals.words) return true;
    final sentence = _typed.trimRight();
    if (sentence.isEmpty) return _typedFromStart;
    return '.!?'.contains(sentence[sentence.length - 1]);
  }

  /// Turns automatic Shift on where a capital is due and off where it is
  /// no longer, leaving a Shift the user chose alone.
  void _updateAutoShift() {
    if (_shift == OskShift.locked) return;
    final wanted = _wantsCapital;
    if (wanted && _shift == OskShift.off) {
      _shift = OskShift.once;
      _shiftAutomatic = true;
    } else if (!wanted && _shift == OskShift.once && _shiftAutomatic) {
      _shift = OskShift.off;
      _shiftAutomatic = false;
    }
  }

  void _remember(String text) {
    if (text.isNotEmpty) _typedSinceBegin = true;
    _typed += text;
    if (_typed.length > 64) {
      _typed = _typed.substring(_typed.length - 32);
      _typedFromStart = false;
    }
  }

  /// The cursor moved or text changed in a way the panel cannot follow.
  void _forgetTyped() {
    _typed = '';
    _typedFromStart = false;
  }

  void _replaceTyped(String replaced, String text) {
    if (_typed.endsWith(replaced)) {
      _typed = _typed.substring(0, _typed.length - replaced.length) + text;
    } else {
      _forgetTyped();
    }
  }
}

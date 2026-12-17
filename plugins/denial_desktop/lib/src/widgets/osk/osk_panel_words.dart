part of 'shell_osk_panel.dart';

/// The word being typed: suggestions, corrections and swiped words.
extension _OskWords on _ShellOskPanelState {
  /// The word just before the cursor.
  String get _word {
    var start = _typed.length;
    while (start > 0 && _isWordCharacter(_typed[start - 1])) {
      start--;
    }
    while (start < _typed.length && _typed[start] == "'") {
      start++;
    }
    return _typed.substring(start);
  }

  /// Suggestions suit the editor, and no input method offers its own.
  bool get _predicts {
    final input = _input;
    if (widget.onPredict == null || input == null || !input.active) {
      return false;
    }
    if (input.legacy ||
        input.inputMethod ||
        input.contentHint &
                (_ContentType.hintHidden | _ContentType.hintSensitive) !=
            0) {
      return false;
    }
    return input.contentPurpose == _ContentType.purposeNormal ||
        input.contentPurpose == _ContentType.purposeAlpha ||
        input.contentPurpose == _ContentType.purposeName;
  }

  /// A finger may swipe across the letters, with or without an editor:
  /// never in a secret field, nor in one an input method composes.
  bool get _swipes {
    if (widget.onSwipe == null || _layer != OskLayer.letters) return false;
    final input = _input;
    if (input == null || !input.active) return true;
    return !input.inputMethod &&
        input.contentHint &
                (_ContentType.hintHidden | _ContentType.hintSensitive) ==
            0;
  }

  /// Corrections suit the editor: not names, and not an editor that
  /// states hints without asking for spellchecking or completion.
  bool get _autocorrects {
    final input = _input;
    if (!widget.autocorrect ||
        !_predicts ||
        input!.contentPurpose == _ContentType.purposeName) {
      return false;
    }
    final hint = input.contentHint;
    final meaningful =
        hint & ~(_ContentType.hintMultiline | _ContentType.hintLatin);
    return meaningful == 0 ||
        hint & (_ContentType.hintSpellcheck | _ContentType.hintCompletion) != 0;
  }

  /// Keeps the word's touches in step with [_typed] and asks about a
  /// changed word.
  void _wordChanged() {
    final word = _word;
    final length = word.runes.length;
    if (_wordTouches.length > length) {
      _wordTouches.removeRange(length, _wordTouches.length);
    }
    while (_wordTouches.length < length) {
      // A word Backspace returned to: where it was touched is gone.
      _wordTouches.insert(0, _unknownTouch);
    }
    if (length == 0) _wordManualCapital = false;
    if (word == _requestedWord) return;
    _requestedWord = word;
    _prediction = null;
    if (word.isEmpty || !_predicts) {
      _strip.value = const _StripSuggestions.empty();
      return;
    }
    widget.onPredict?.call(
      ShellOskWordRequest(
        serial: ++_predictionSerial,
        word: word,
        touchX: [for (final touch in _wordTouches) touch.dx],
        touchY: [for (final touch in _wordTouches) touch.dy],
        manualCapital: _wordManualCapital,
      ),
    );
  }

  String _formatSwipedWord(String word, OskShift shift) {
    if (word.isEmpty || shift == OskShift.off) return word;
    if (shift == OskShift.locked) return word.toUpperCase();
    // Keep words that already have their own capitals ("I'm", "Monday").
    if (word != word.toLowerCase()) return word;
    final first = word[0];
    final upper = _layout.capitals[first] ?? first.toUpperCase();
    return upper + word.substring(1);
  }

  bool get _needsSwipeSpace {
    if (_typed.isEmpty) return false;
    final last = _typed[_typed.length - 1];
    return !' \n\t([{"\'/-'.contains(last);
  }

  void _handlePrediction(DenialTextPrediction prediction) {
    final nextLanguages = prediction.languages.toSet();
    final languagesChanged = !setEquals(_languages, nextLanguages);
    _languages = nextLanguages;
    final word = prediction.word;
    if (prediction.serial != _predictionSerial) {
      if (languagesChanged && _word.isNotEmpty && _predicts) {
        _requestedWord = null;
        _prediction = null;
        _wordChanged();
      }
      return;
    }
    if (word.isEmpty) {
      if (prediction.serial != _pendingSwipeSerial) return;
      _pendingSwipeSerial = null;
      final best = prediction.correction;
      if (best == null || best.isEmpty) return;
      final shift = _pendingSwipeShift;
      final committed = _formatSwipedWord(best, shift);
      final alts = <String>[
        committed,
        for (final suggestion in prediction.suggestions)
          if (suggestion.isNotEmpty) _formatSwipedWord(suggestion, shift),
      ];
      final uniqueAlts = <String>[];
      for (final alt in alts) {
        if (!uniqueAlts.contains(alt)) uniqueAlts.add(alt);
        if (uniqueAlts.length >= 3) break;
      }
      final prefix = _needsSwipeSpace ? ' ' : '';
      final beforeShift = _shift;
      _noteOskEdit();
      widget.onKey?.call(ShellOskKeyIntent.text(prefix + committed));
      _remember(prefix + committed);
      _undo = null;
      _autoSpace = false;
      _wordTouches.clear();
      _wordManualCapital = false;
      _requestedWord = null;
      _prediction = null;
      _swiped = _SwipedWord(prefix, committed, uniqueAlts);
      _strip.value = _StripSuggestions(words: uniqueAlts);
      if (_shift == OskShift.once) {
        _shift = OskShift.off;
        _shiftAutomatic = false;
      }
      _updateAutoShift();
      if (_shift != beforeShift) _rebuild(() {});
      return;
    }
    if (word != _requestedWord) {
      return;
    }
    _prediction = prediction;
    final correction = prediction.correction;
    final rejected = _rejectedCorrections.contains(word.toLowerCase());
    final committed = _autocorrects && !rejected ? correction : null;
    _strip.value = _StripSuggestions(
      words: [
        committed ?? word,
        if (committed != null) word else ?correction,
        ...prediction.suggestions,
      ].take(3).toList(growable: false),
      autoCommit: committed != null,
    );
  }

  /// A space or punctuation mark that replaces a mistyped word with its
  /// correction, the mark included: one replacement, never a replacement
  /// and a key, which an editor may apply in either order. Enter types
  /// as it is; it may submit.
  _Autocorrection? _correctWord(String separator) {
    final word = _word;
    final correction = _prediction?.correction;
    if (!_autocorrects ||
        separator == '\n' ||
        correction == null ||
        word.isEmpty ||
        word != _requestedWord ||
        _rejectedCorrections.contains(word.toLowerCase())) {
      return null;
    }
    widget.onKey?.call(ShellOskKeyIntent.replace(word, correction + separator));
    _replaceTyped(word, correction + separator);
    return _Autocorrection(word, correction, separator);
  }

  void _pickSuggestion(String choice) {
    final swiped = _swiped;
    if (swiped != null) {
      widget.onKeyDown?.call();
      if (choice != swiped.word) {
        _noteOskEdit();
        widget.onKey?.call(ShellOskKeyIntent.replace(swiped.word, choice));
        _replaceTyped(swiped.word, choice);
        final reordered = [
          choice,
          for (final alt in swiped.alternatives)
            if (alt != choice) alt,
        ];
        _swiped = _SwipedWord(swiped.prefix, choice, reordered);
        _strip.value = _StripSuggestions(words: reordered);
      }
      return;
    }
    final word = _word;
    if (word.isEmpty) return;
    widget.onKeyDown?.call();
    _noteOskEdit();
    _update(() {
      if (choice == word) {
        _rejectedCorrections.add(word.toLowerCase());
        widget.onKey?.call(const ShellOskKeyIntent.space());
      } else {
        widget.onKey?.call(ShellOskKeyIntent.replace(word, '$choice '));
      }
      _replaceTyped(word, '$choice ');
      _autoSpace = true;
      if (_layer != OskLayer.letters && !_isNumericEditor) {
        _layer = OskLayer.letters;
        _shift = OskShift.off;
        _shiftAutomatic = false;
      }
    });
  }

  /// The layout's own accents first, then those of the languages
  /// predictions are installed for.
  List<String> _accentsFor(OskKeySpec spec) {
    if (!spec.isLetter) return const [];
    return {
      for (final language in {_layout.language, ..._languages})
        ...?oskAccents[language]?[spec.value],
    }.toList(growable: false);
  }

  Offset _touchOffset(_Touch touch) {
    final geometry = _geometry;
    if (geometry == null) return _unknownTouch;
    final center = touch.key.rect.center;
    return Offset(
      (touch.position.dx - center.dx) / geometry.pitch,
      (touch.position.dy - center.dy) / geometry.rowPitch,
    );
  }
}

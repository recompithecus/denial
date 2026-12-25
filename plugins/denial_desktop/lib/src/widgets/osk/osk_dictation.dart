import 'dart:async';

import 'package:denial_flutter_sdk/system_services.dart'
    show
        SpeechError,
        SpeechEvent,
        SpeechFinal,
        SpeechLevel,
        SpeechPartial,
        SpeechProvider,
        SpeechStopped;
import 'package:flutter/foundation.dart';

/// Why dictation could not start or go on, in the words the strip says.
enum OskDictationError {
  /// The microphone cannot be opened: "Microphone access is off".
  micOff,

  /// No model for the language: "No speech model installed".
  noModel,

  /// A speech server cannot be reached or did not answer.
  unreachable,

  /// Anything else.
  failed,
}

/// The keyboard's dictation (DIRECTION.md, feature A): the mic starts and
/// stops a session with the speech provider, the phrase still being heard
/// shows in the strip, and each finished phrase goes to [commit] at once.
/// A key ends dictation: what was heard lands as it stands. Errors show in
/// words and clear after [errorShown] or at the next key.
class OskDictation extends ChangeNotifier {
  OskDictation(
    this._provider, {
    required this.commit,
    required this.onStart,
  }) {
    _events = _provider.events.listen(_onEvent);
    unawaited(_checkAvailable());
  }

  final SpeechProvider _provider;

  /// Types a finished phrase at the caret.
  final ValueChanged<String> commit;

  /// Runs as dictation starts: lets go of a held Ctrl or Alt, which would
  /// turn the first dictated letter into a shortcut.
  final VoidCallback onStart;

  /// How long an error stays in the strip.
  static const errorShown = Duration(seconds: 5);

  /// Level samples kept for the waveform, one per signal (~60 ms).
  static const levelsKept = 96;

  late final StreamSubscription<SpeechEvent> _events;
  Timer? _errorTimer;
  int? _session;
  bool _starting = false;
  bool _stopping = false;
  bool _disposed = false;

  bool _available = false;

  /// A provider is on the bus or can be activated: the mic shows.
  bool get available => _available;

  /// Listening: from the tap until the session ends.
  bool get active => _session != null || _starting;

  /// The phrase still being heard; empty before its first word.
  String get partial => _partial;
  String _partial = '';

  /// How many of [partial]'s words stayed the same in the last update:
  /// the rest the model may still change.
  int get stableWords => _stableWords;
  int _stableWords = 0;

  /// The newest phrase that landed, for its rise out of the strip; its
  /// count changes with every phrase.
  (int, String)? get landed => _landed;
  (int, String)? _landed;
  int _landedCount = 0;

  /// Recent microphone levels, oldest first.
  List<double> get levels => List.unmodifiable(_levels);
  final _levels = <double>[];

  OskDictationError? get error => _error;
  OskDictationError? _error;

  Future<void> _checkAvailable() async {
    final available = await _provider.available();
    if (_disposed || available == _available) return;
    _available = available;
    notifyListeners();
  }

  /// The mic: starts dictation, or stops it, and what was heard lands.
  Future<void> toggle() async {
    if (active) return stop();
    clearError();
    onStart();
    _starting = true;
    _stopping = false;
    _partial = '';
    _stableWords = 0;
    _levels.clear();
    notifyListeners();
    try {
      final session = await _provider.start();
      if (_disposed) return;
      _session = session;
    } on Object {
      _session = null;
      _showError(OskDictationError.failed);
    }
    _starting = false;
    if (!_disposed) notifyListeners();
  }

  /// Ends dictation: the provider sends what it heard as final phrases.
  Future<void> stop() async {
    if (_session == null || _stopping) return;
    _stopping = true;
    await _provider.stop();
  }

  /// Ends dictation and drops the phrase still in the strip; phrases
  /// already typed stay.
  Future<void> cancel() async {
    if (_session == null) return;
    _partial = '';
    _end();
    await _provider.cancel();
  }

  /// A key while dictating: the words heard land as they stand, and
  /// dictation ends before the key acts. Clears an error too.
  void keyEnds() {
    clearError();
    if (_session == null) return;
    final heard = _partial.trim();
    _partial = '';
    _end();
    if (heard.isNotEmpty) _land(heard);
    unawaited(_provider.cancel());
  }

  void clearError() {
    if (_error == null) return;
    _errorTimer?.cancel();
    _error = null;
    notifyListeners();
  }

  void _onEvent(SpeechEvent event) {
    if (event.session != _session) return;
    switch (event) {
      case SpeechPartial(:final text):
        final before = _words(_partial);
        final now = _words(text);
        var same = 0;
        while (same < before.length &&
            same < now.length &&
            before[same] == now[same]) {
          same++;
        }
        _partial = text;
        _stableWords = same;
      case SpeechFinal(:final text):
        _partial = '';
        _stableWords = 0;
        if (text.trim().isNotEmpty) _land(text.trim());
      case SpeechLevel(:final level):
        _levels.add(level.clamp(0.0, 1.0).toDouble());
        if (_levels.length > levelsKept) _levels.removeAt(0);
      case SpeechError(:final code):
        _showError(errorFor(code));
      case SpeechStopped():
        _partial = '';
        _end();
    }
    notifyListeners();
  }

  /// The strip's words for an error code of the contract.
  static OskDictationError errorFor(String code) => switch (code) {
    'mic-unavailable' => OskDictationError.micOff,
    'no-model' || 'no-language' => OskDictationError.noModel,
    'engine-unreachable' || 'engine-timeout' => OskDictationError.unreachable,
    _ => OskDictationError.failed,
  };

  void _land(String text) {
    commit(text);
    _landed = (++_landedCount, text);
  }

  void _end() {
    _session = null;
    _stopping = false;
    _levels.clear();
    notifyListeners();
  }

  void _showError(OskDictationError error) {
    _session = null;
    _errorTimer?.cancel();
    _error = error;
    _errorTimer = Timer(errorShown, clearError);
  }

  static List<String> _words(String text) =>
      text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  @override
  void dispose() {
    _disposed = true;
    _errorTimer?.cancel();
    unawaited(_events.cancel());
    if (_session != null) unawaited(_provider.cancel());
    super.dispose();
  }
}

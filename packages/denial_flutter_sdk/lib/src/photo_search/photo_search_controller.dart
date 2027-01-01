import 'dart:async';

import 'package:flutter/foundation.dart';

import 'photo_search_models.dart';
import 'photo_search_service.dart';

/// What the photos under a search show now.
@immutable
class PhotoResults {
  const PhotoResults({
    required this.asked,
    required this.answer,
    required this.pending,
    required this.late,
  });

  static const PhotoResults none = PhotoResults(
    asked: null,
    answer: null,
    pending: false,
    late: false,
  );

  /// What the shell asks for now: the query, or the photo More like this
  /// starts from; null while photos are not asked for.
  final PhotoRequest? asked;

  /// The last answer, possibly to an older request while [pending].
  final PhotoAnswer? answer;

  /// [asked] has no answer yet: what shows answers an older request.
  final bool pending;

  /// [pending] for long (a model loading) with nothing to show yet.
  final bool late;

  List<PhotoHit> get hits => answer?.hits ?? const [];
}

/// A Search or a Similar request.
@immutable
class PhotoRequest {
  const PhotoRequest.search(String this.text) : path = null;
  const PhotoRequest.similar(String this.path) : text = null;

  final String? text;
  final String? path;

  bool get isSimilar => path != null;

  @override
  bool operator ==(Object other) =>
      other is PhotoRequest && other.text == text && other.path == path;

  @override
  int get hashCode => Object.hash(text, path);
}

/// The drawer's photo search: asks the service after a typing pause, keeps
/// only the answer to the newest request, and follows the index state.
/// Apps never wait for it. Without the service it stays [available] false
/// and asks nothing, so the drawer is as it was.
class PhotoSearchController extends ChangeNotifier {
  PhotoSearchController(this._open);

  /// Opens the service, or null when it is not installed.
  final Future<PhotoSearchService?> Function() _open;

  /// Letters before photos are asked for: one or two say nothing to the
  /// description model.
  static const int minLetters = 3;

  /// The contract's limit for the drawer; it shows 8 and "+N".
  static const int limit = 50;
  static const Duration debounce = Duration(milliseconds: 150);

  /// After this with no answer and nothing shown, empty places show.
  static const Duration lateAfter = Duration(milliseconds: 300);
  static const Duration changedCoalesce = Duration(milliseconds: 250);

  PhotoSearchService? _service;
  StreamSubscription<void>? _changes;
  bool? _available;
  bool _enabled = true;
  bool _disposed = false;

  PhotoRequest? _asked;
  PhotoRequest? _answeredFor;
  PhotoAnswer? _answer;
  bool _late = false;
  int _generation = 0;
  Timer? _debounce;
  Timer? _lateTimer;
  Timer? _changedTimer;
  PhotoIndexState _state = PhotoIndexState.empty;

  /// Null until known; false when the service is not installed.
  bool? get available => _available;
  PhotoIndexState get indexState => _state;

  PhotoResults get results {
    final asked = _asked;
    if (asked == null) return PhotoResults.none;
    final pending = _answeredFor != asked;
    return PhotoResults(
      asked: asked,
      answer: _answer,
      pending: pending,
      late: pending && _late && (_answer?.hits.isEmpty ?? true),
    );
  }

  /// Finds the service once. Safe to call again.
  Future<void> start() async {
    if (_available != null) return;
    final service = await _open();
    if (_disposed) {
      await service?.close();
      return;
    }
    _service = service;
    _available = service != null;
    if (service != null) {
      _changes = service.changed.listen((_) => _onChanged());
      await _refreshState();
    }
    _notify();
  }

  /// Off while the screen is locked: nothing is asked, nothing kept.
  set enabled(bool value) {
    if (value == _enabled) return;
    _enabled = value;
    if (!value) clear();
  }

  /// The drawer's query changed. Photos follow after [debounce], from
  /// [minLetters] letters; a shorter query clears them.
  void query(String text) {
    final trimmed = text.trim();
    if (trimmed.length < minLetters || !_ready) {
      _setAsked(null);
      return;
    }
    final request = PhotoRequest.search(trimmed);
    if (request == _asked) return;
    _setAsked(request);
    _debounce = Timer(debounce, () => _send(request));
  }

  /// Photos like [path], at once.
  void similar(String path) {
    if (!_ready) return;
    final request = PhotoRequest.similar(path);
    _setAsked(request);
    _send(request);
  }

  /// Forgets the search, as the drawer closes or the field empties.
  void clear() {
    final had = _asked != null || _answer != null;
    _setAsked(null);
    _answer = null;
    _answeredFor = null;
    if (had) unawaited(_service?.cancel());
    _notify();
  }

  bool get _ready => _enabled && _available == true;

  void _setAsked(PhotoRequest? request) {
    _debounce?.cancel();
    _lateTimer?.cancel();
    _late = false;
    _generation++;
    _asked = request;
    if (request == null) {
      _answer = null;
      _answeredFor = null;
    } else {
      _lateTimer = Timer(debounce + lateAfter, () {
        _late = true;
        _notify();
      });
    }
    _notify();
  }

  Future<void> _send(PhotoRequest request) async {
    final service = _service;
    if (service == null) return;
    final generation = _generation;
    final answer = request.isSimilar
        ? await service.similar(request.path!, limit)
        : await service.search(request.text!, limit);
    // A late answer to an older request never shows.
    if (_disposed || generation != _generation || _asked != request) return;
    if (answer.status == PhotoSearchStatus.cancelled) return;
    _lateTimer?.cancel();
    _late = false;
    _answer = answer;
    _answeredFor = request;
    _notify();
  }

  void _onChanged() {
    _changedTimer?.cancel();
    _changedTimer = Timer(changedCoalesce, () async {
      await _refreshState();
      final asked = _asked;
      // The still-current search, again: new photos are findable at once.
      if (asked != null && _answeredFor == asked) {
        _generation++;
        await _send(asked);
      }
    });
  }

  Future<void> _refreshState() async {
    final service = _service;
    if (service == null) return;
    final state = await service.state();
    if (_disposed || state == _state) return;
    _state = state;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _lateTimer?.cancel();
    _changedTimer?.cancel();
    unawaited(_changes?.cancel());
    final service = _service;
    if (service != null) {
      unawaited(service.cancel().whenComplete(service.close));
    }
    super.dispose();
  }
}

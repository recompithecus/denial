import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Follows one file name in [folders], which need not exist yet: a missing
/// folder is awaited in its nearest existing ancestor, as the launcher does
/// for its application folders.
///
/// It sees what inotify sees of the folder itself: a file renamed over,
/// written in place, created or deleted. It does not see a symlink above the
/// folder pointing elsewhere (a Nix profile switch), nor a symlinked file's
/// target written in place; [arm] finds the first again when called.
class ShellThemeWatch {
  ShellThemeWatch(this.folders, this.name, this.onChanged);

  final List<String> folders;
  final String name;

  /// Called shortly after the last of a burst of events.
  final void Function() onChanged;

  static const Duration _burst = Duration(milliseconds: 50);

  final Map<_Place, StreamSubscription<FileSystemEvent>> _watched = {};

  /// Places that could not be watched: logged once and left alone, since
  /// trying again would fail again, at once and for ever.
  final Set<_Place> _unwatchable = {};
  Timer? _timer;
  bool _cancelled = false;

  /// Watches where the file is, or would appear, now. Call it before each
  /// read, so that no change falls between the two.
  Future<void> arm() async {
    // A folder may appear between looking and watching: look again until
    // nothing moved.
    for (var attempt = 0; attempt < 8 && !_cancelled; attempt++) {
      final places = <_Place>{
        for (final folder in folders) ?await _place(folder),
      }..removeAll(_unwatchable);
      if (_cancelled || setEquals(places, _watched.keys.toSet())) return;
      for (final place in _watched.keys.toSet().difference(places)) {
        unawaited(_watched.remove(place)?.cancel());
      }
      places.difference(_watched.keys.toSet()).forEach(_watch);
    }
  }

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    for (final subscription in _watched.values) {
      unawaited(subscription.cancel());
    }
    _watched.clear();
  }

  void _watch(_Place place) {
    void ended() {
      // The folder itself went away.
      _watched.remove(place);
      _changed();
    }

    void failed(Object error) {
      _watched.remove(place);
      if (_unwatchable.add(place)) {
        debugPrint('Theme files: cannot watch ${place.folder}: $error');
      }
    }

    try {
      _watched[place] = Directory(place.folder).watch().listen(
        (event) {
          if (_names(event).contains(place.awaited)) _changed();
        },
        onDone: ended,
        onError: failed,
        cancelOnError: true,
      );
    } on FileSystemException catch (error) {
      failed(error);
    }
  }

  static Iterable<String> _names(FileSystemEvent event) => [
    p.basename(event.path),
    if (event is FileSystemMoveEvent && event.destination != null)
      p.basename(event.destination!),
  ];

  void _changed() {
    if (_cancelled) return;
    _timer?.cancel();
    _timer = Timer(_burst, onChanged);
  }

  /// Where to look for [folder]'s file: the folder, or the nearest ancestor
  /// that exists and the name of the next folder down.
  Future<_Place?> _place(String folder) async {
    var awaited = name;
    var at = folder;
    while (!await Directory(at).exists()) {
      final parent = p.dirname(at);
      if (parent == at) return null;
      awaited = p.basename(at);
      at = parent;
    }
    try {
      final target = await Directory(at).resolveSymbolicLinks();
      return (folder: at, target: target, awaited: awaited);
    } on FileSystemException {
      return null;
    }
  }
}

/// A watched folder, what it resolves to, and the name awaited in it.
typedef _Place = ({String folder, String target, String awaited});

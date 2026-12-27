import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Follows one file name in [folders], each `<data dir>/denial/themes`,
/// which need not exist yet.
///
/// It watches the themes folder and the two above it, up to the data
/// folder, so it sees the file replaced, written, created or deleted, and a
/// folder on the way made, renamed away or, being a link, turned. A data
/// folder that does not exist is awaited in its nearest existing ancestor.
/// A change above the data folder (a Nix profile switch) and a symlinked
/// file's target written in place are not seen; [arm] finds the first again
/// when called.
class ShellThemeWatch {
  ShellThemeWatch(this.folders, this.name, this.onChanged);

  final List<String> folders;
  final String name;

  /// Called shortly after the last of a burst of events.
  final void Function() onChanged;

  static const Duration _burst = Duration(milliseconds: 50);

  final Map<_Place, StreamSubscription<FileSystemEvent>> _watched = {};

  /// Places that could not be watched: left alone, since trying again would
  /// fail again, at once and for ever, until the folder above says it
  /// changed. Each is logged once.
  final Set<_Place> _unwatchable = {};
  final Set<String> _logged = {};
  Timer? _timer;
  bool _cancelled = false;

  /// Watches where the file is, or would appear, now. Call it before each
  /// read, so that no change falls between the two.
  Future<void> arm() async {
    // A folder may appear between looking and watching: look again until
    // nothing moved.
    for (var attempt = 0; attempt < 8 && !_cancelled; attempt++) {
      final places = <_Place>{
        for (final folder in folders) ...await _placesOf(folder),
      }..removeAll(_unwatchable);
      final watched = _watched.keys.toSet();
      if (_cancelled || setEquals(places, watched)) return;
      watched.difference(places).forEach(_drop);
      places.difference(watched).forEach(_watch);
    }
  }

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    _watched.keys.toList().forEach(_drop);
  }

  void _drop(_Place place) => unawaited(_watched.remove(place)?.cancel());

  void _watch(_Place place) {
    void failed(Object error) {
      _watched.remove(place);
      _unwatchable.add(place);
      if (_logged.add(place.folder)) {
        debugPrint('Theme files: cannot watch ${place.folder}: $error');
      }
    }

    try {
      _watched[place] = Directory(place.folder).watch().listen(
        (event) {
          if (!_names(event).contains(place.awaited)) return;
          _forget(p.join(place.folder, place.awaited));
          _changed();
        },
        onDone: () {
          // The folder itself was moved or deleted.
          _watched.remove(place);
          _forget(place.folder);
          _changed();
        },
        onError: failed,
        cancelOnError: true,
      );
    } on FileSystemException catch (error) {
      failed(error);
    }
  }

  /// Stops watching [folder] and below: what has that path now may be
  /// another folder, while a watch stays with the one it was put on.
  void _forget(String folder) {
    bool within(_Place place) =>
        place.folder == folder || p.isWithin(folder, place.folder);
    _watched.keys.where(within).toList().forEach(_drop);
    _unwatchable.removeWhere(within);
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

  /// The folders to watch for the file in [themes], and the name awaited in
  /// each: from the data folder down as far as they exist, or the nearest
  /// ancestor when it does not.
  Future<List<_Place>> _placesOf(String themes) async {
    final denial = p.dirname(themes);
    final data = p.dirname(denial);
    final places = <_Place>[];
    for (final (folder, awaited) in [
      (data, p.basename(denial)),
      (denial, p.basename(themes)),
      (themes, name),
    ]) {
      final place = await _placeAt(folder, awaited);
      if (place == null) break;
      places.add(place);
    }
    var at = data;
    while (places.isEmpty && p.dirname(at) != at) {
      final place = await _placeAt(p.dirname(at), p.basename(at));
      if (place != null) places.add(place);
      at = p.dirname(at);
    }
    return places;
  }

  static Future<_Place?> _placeAt(String folder, String awaited) async {
    try {
      final target = await Directory(folder).resolveSymbolicLinks();
      if (!await Directory(target).exists()) return null;
      return (folder: folder, target: target, awaited: awaited);
    } on FileSystemException {
      return null;
    }
  }
}

/// A watched folder, what it resolves to, and the name awaited in it.
typedef _Place = ({String folder, String target, String awaited});

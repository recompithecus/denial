import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'shell_theme_fonts.dart';

/// Follows the theme [id] in [folders], each `<data dir>/denial/themes`,
/// which need not exist yet: its single file, its package's `theme.json`
/// and its package's fonts and icons.
///
/// It watches the themes folder and the two above it, up to the data
/// folder, and the package's folders below, so it sees a file replaced,
/// written, created or deleted, and a folder on the way made, renamed away
/// or, being a link, turned. A data folder that does not exist is awaited in
/// its nearest existing ancestor. A change above the data folder (a Nix
/// profile switch) and a symlinked file's target written in place are not
/// seen; [arm] finds the first again when called.
class ShellThemeWatch {
  ShellThemeWatch(this.folders, this.id, this.onChanged);

  final List<String> folders;
  final String id;

  /// Called shortly after the last of a burst of events.
  final void Function() onChanged;

  static const Duration _burst = Duration(milliseconds: 50);

  /// Icons are many files: wait until they have all come.
  static const Duration _icons = Duration(milliseconds: 150);

  /// Where the theme's files are awaited now, and the one watch on each
  /// real folder of them: two data folders can be links to one.
  Set<_Place> _places = {};
  final Map<String, StreamSubscription<FileSystemEvent>> _watched = {};

  /// Folders that could not be watched: left alone, since trying again
  /// would fail again, at once and for ever, until the folder above says it
  /// changed. Each is logged once.
  final Set<String> _unwatchable = {};
  final Set<String> _logged = {};
  Timer? _timer;
  bool _cancelled = false;

  /// Watches where the files are, or would appear, now. Call it before each
  /// read, so that no change falls between the two.
  Future<void> arm() async {
    // A folder may appear between looking and watching: look again until
    // nothing moved.
    for (var attempt = 0; attempt < 8 && !_cancelled; attempt++) {
      final places = <_Place>{
        for (final folder in folders) ...await _placesOf(folder),
      };
      if (_cancelled) return;
      _places = places;
      final targets = {for (final place in places) place.target};
      final missing = targets
          .difference(_watched.keys.toSet())
          .difference(_unwatchable);
      _watched.keys.toSet().difference(targets).forEach(_drop);
      if (missing.isEmpty) return;
      missing.forEach(_watch);
    }
  }

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    _watched.keys.toList().forEach(_drop);
  }

  void _drop(String target) => unawaited(_watched.remove(target)?.cancel());

  void _watch(String target) {
    void failed(Object error) {
      _watched.remove(target);
      _unwatchable.add(target);
      if (_logged.add(target)) {
        debugPrint('Theme files: cannot watch $target: $error');
      }
    }

    try {
      _watched[target] = Directory(target).watch().listen(
        (event) {
          final names = _names(event);
          for (final place in _places.toList()) {
            if (place.target != target) continue;
            for (final name in names.where(place.awaits)) {
              _forget(p.join(place.folder, name));
              _changed(name.endsWith('.svg') ? _icons : _burst);
            }
          }
        },
        onDone: () {
          // The folder itself was moved or deleted.
          _watched.remove(target);
          for (final place in _places.toList()) {
            if (place.target == target) _forget(place.folder);
          }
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
    for (final place in _places.toList()) {
      if (place.folder != folder && !p.isWithin(folder, place.folder)) continue;
      _places.remove(place);
      _unwatchable.remove(place.target);
      _drop(place.target);
    }
  }

  static Set<String> _names(FileSystemEvent event) => {
    p.basename(event.path),
    if (event is FileSystemMoveEvent && event.destination != null)
      p.basename(event.destination!),
  };

  void _changed([Duration quiet = _burst]) {
    if (_cancelled) return;
    _timer?.cancel();
    _timer = Timer(quiet, onChanged);
  }

  /// The folders to watch for the theme in [themes]: from the data folder
  /// down as far as they exist, or the nearest ancestor when it does not.
  Future<List<_Place>> _placesOf(String themes) async {
    final denial = p.dirname(themes);
    final data = p.dirname(denial);
    final package = p.join(themes, id);
    final places = <_Place>[];
    for (final (folder, awaited) in [
      (data, [p.basename(denial)]),
      (denial, [p.basename(themes)]),
      (themes, [id, '$id.json']),
      (package, ['theme.json', 'fonts', 'icons']),
      (p.join(package, 'fonts'), const <String>[]),
      (p.join(package, 'icons'), const <String>[]),
    ]) {
      final place = await _placeAt(folder, awaited);
      // A package may have either folder without the other.
      if (place == null) continue;
      places.add(place);
    }
    var at = data;
    while (places.isEmpty && p.dirname(at) != at) {
      final place = await _placeAt(p.dirname(at), [p.basename(at)]);
      if (place != null) places.add(place);
      at = p.dirname(at);
    }
    return places;
  }

  static Future<_Place?> _placeAt(String folder, List<String> awaited) async {
    try {
      final target = await Directory(folder).resolveSymbolicLinks();
      if (!await Directory(target).exists()) return null;
      return _Place(folder, target, awaited);
    } on FileSystemException {
      return null;
    }
  }
}

/// A folder on the way to a theme, what it resolves to, and the names that
/// matter in it: any font's or icon's when it lists none.
class _Place {
  const _Place(this.folder, this.target, this._awaited);

  final String folder;
  final String target;
  final List<String> _awaited;

  bool awaits(String name) => _awaited.isEmpty
      ? ShellThemeFonts.isFont(name) || name.endsWith('.svg')
      : _awaited.contains(name);
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'shell_design_tokens.dart';
import 'shell_theme_file.dart';

/// The theme files in [folders]; the first folder that has a file for an id
/// gives that theme.
class ShellThemeFiles {
  ShellThemeFiles(this.folders);

  final List<String> folders;

  /// The last version of each id's file: its content, and the theme and
  /// `shell` section in use since, which a refused version leaves alone.
  final Map<String, _Version> _versions = {};

  /// The theme [id]'s file gives, or null without one. A file that stopped
  /// being valid keeps its last good theme. The same `shell` section gives
  /// the same instance, which is how the shell compares themes.
  Future<ShellDesignTokens?> read(String id) async {
    if (!ShellThemeFile.isId(id)) return null;
    final path = await _find(id);
    if (path == null) {
      _versions.remove(id);
      return null;
    }
    final String text;
    try {
      text = await _readText(path);
    } on Exception catch (error) {
      return _refuse(id, path, '$error', error);
    }
    final last = _versions[id];
    if (last?.content == text) return last?.tokens;
    try {
      final unknown = <String>[];
      final json = ShellThemeFile.section(text, id, unknown);
      if (json == null) {
        // No theme for the shell: as if there were no file.
        _versions[id] = (content: text, section: null, tokens: null);
        return null;
      }
      final section = jsonEncode(json);
      final tokens = section == last?.section
          ? last?.tokens
          : ShellThemeFile.tokens(json, id, unknown);
      _versions[id] = (content: text, section: section, tokens: tokens);
      if (unknown.isNotEmpty) {
        debugPrint('Theme file $path: unknown ${unknown.join(', ')}');
      }
      return tokens;
    } on FormatException catch (error) {
      return _refuse(id, path, text, error.message);
    }
  }

  /// Keeps the last good theme of [id]; logs once for each bad [content].
  ShellDesignTokens? _refuse(
    String id,
    String path,
    String content,
    Object reason,
  ) {
    final last = _versions[id];
    if (last?.content != content) {
      debugPrint(
        'Theme file $path refused: $reason'
        '${last?.tokens == null ? '' : '; keeping its last good version'}',
      );
      _versions[id] = (
        content: content,
        section: last?.section,
        tokens: last?.tokens,
      );
    }
    return last?.tokens;
  }

  Future<String?> _find(String id) async {
    for (final folder in folders) {
      final path = p.join(folder, '$id.json');
      // Follows symlinks, as a Nix profile's files are.
      final type = await FileSystemEntity.type(path);
      if (type == FileSystemEntityType.file) return path;
    }
    return null;
  }

  Future<String> _readText(String path) async {
    final bytes = BytesBuilder(copy: false);
    const most = ShellThemeFile.maximumBytes;
    await File(path).openRead(0, most + 1).forEach(bytes.add);
    if (bytes.length > most) {
      throw const FormatException('larger than 1 MiB');
    }
    return utf8.decode(bytes.takeBytes());
  }
}

typedef _Version = ({
  String content,
  String? section,
  ShellDesignTokens? tokens,
});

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
      };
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
      // The folder itself went away, or can no longer be watched.
      _watched.remove(place);
      _changed();
    }

    try {
      _watched[place] = Directory(place.folder).watch().listen(
        (event) {
          if (_names(event).contains(place.awaited)) _changed();
        },
        onDone: ended,
        onError: (Object _) => ended(),
        cancelOnError: true,
      );
    } on FileSystemException catch (error) {
      debugPrint('Theme files: cannot watch ${place.folder}: $error');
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

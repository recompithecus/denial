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
    } catch (error) {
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
    } catch (error) {
      // Whatever goes wrong: a deeply nested file overflows the stack and an
      // endless number cannot be written back, and neither is an Exception.
      return _refuse(id, path, text, error);
    }
  }

  /// Keeps the last good theme of [id]; logs once for each bad [content].
  ShellDesignTokens? _refuse(
    String id,
    String path,
    String content,
    Object error,
  ) {
    final last = _versions[id];
    if (last?.content != content) {
      final reason = switch (error) {
        FormatException(:final message) => message,
        FileSystemException() => '$error',
        _ => 'it cannot be read (${error.runtimeType})',
      };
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
    final file = bytes.takeBytes();
    if (file case [0xef, 0xbb, 0xbf, ...]) {
      throw const FormatException('starts with a byte order mark');
    }
    return utf8.decode(file);
  }
}

typedef _Version = ({
  String content,
  String? section,
  ShellDesignTokens? tokens,
});

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'shell_design_tokens.dart';
import 'shell_state_style.dart' show ShellSurfaces;
import 'shell_theme_file.dart';
import 'shell_theme_fonts.dart';

/// The themes in [folders], each a package `<id>/theme.json` with its fonts
/// beside it, or a single file `<id>.json`. The first folder that has either
/// for an id gives that theme; the package goes before the file.
class ShellThemeFiles {
  ShellThemeFiles(this.folders);

  final List<String> folders;

  /// The last version of each id's file: its content, and the theme and
  /// `shell` section in use since, which a refused version leaves alone.
  final Map<String, _Version> _versions = {};
  final ShellThemeFonts _fonts = ShellThemeFonts();

  /// The accent the theme [id] suggests, as last [read].
  Color? accentOf(String id) => _versions[id]?.accent;

  /// What the theme [id] makes surfaces of, as last [read], whether or not
  /// its file has a section for the shell.
  ShellSurfaces? surfacesOf(String id) => _versions[id]?.surfaces;

  /// The theme [id]'s file gives, or null without one. A file that stopped
  /// being valid keeps its last good theme. The same `shell` section with
  /// the same fonts gives the same instance, which is how the shell compares
  /// themes.
  Future<ShellDesignTokens?> read(String id) async {
    if (!ShellThemeFile.isId(id)) return null;
    final found = await _find(id);
    if (found == null) {
      _versions.remove(id);
      return null;
    }
    final (:path, :package) = found;
    final String text;
    try {
      text = await _readText(path);
    } catch (error) {
      return _refuse(id, path, '$error', error);
    }
    final last = _versions[id];
    // Before the tokens: they name the fonts as the engine has them.
    final families = package == null
        ? const <String, String>{}
        : await _fonts.load(p.join(package, 'fonts'));
    if (last?.content == text && identical(last?.families, families)) {
      return last?.tokens;
    }
    try {
      final unknown = <String>[];
      final parts = ShellThemeFile.parts(text, id, unknown);
      final section = parts.shell == null ? null : jsonEncode(parts.shell);
      final tokens = section == null
          // No tokens of its own for the shell.
          ? null
          : section == last?.section &&
                parts.surfaces == last?.surfaces &&
                mapEquals(families, last?.families)
          ? last?.tokens
          : ShellThemeFile.tokens(
              parts.shell,
              id,
              unknown,
              surfaces: parts.surfaces,
              families: families,
            );
      _versions[id] = (
        content: text,
        section: section,
        families: families,
        tokens: tokens,
        surfaces: parts.surfaces,
        accent: parts.accent,
      );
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
        families: last?.families ?? const {},
        tokens: last?.tokens,
        surfaces: last?.surfaces,
        accent: last?.accent,
      );
    }
    return last?.tokens;
  }

  /// The theme's JSON, and the folder of its package when it has one.
  Future<({String path, String? package})?> _find(String id) async {
    for (final folder in folders) {
      final package = p.join(folder, id);
      for (final (path, package) in [
        (p.join(package, 'theme.json'), package),
        (p.join(folder, '$id.json'), null),
      ]) {
        // Follows symlinks, as a Nix profile's files are.
        final type = await FileSystemEntity.type(path);
        if (type == FileSystemEntityType.file) {
          return (path: path, package: package);
        }
      }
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
  Map<String, String> families,
  ShellDesignTokens? tokens,
  ShellSurfaces? surfaces,
  Color? accent,
});

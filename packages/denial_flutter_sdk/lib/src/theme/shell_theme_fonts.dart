import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:ui' show loadFontFromList;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'shell_theme_fields.dart' show themeQuote;

/// The fonts of a theme package's `fonts` folder.
///
/// A theme names its fonts by their own family names. The engine keeps a
/// font for as long as the shell runs, so each is loaded under a name only
/// the theme gets ([load] says which): the next theme, or the user's own
/// font setting, never finds it.
class ShellThemeFonts {
  ShellThemeFonts();

  static const int most = 8;
  static const int maximumBytes = 8 * 1024 * 1024;

  static bool isFont(String name) =>
      const {'.ttf', '.otf'}.contains(p.extension(name).toLowerCase());

  /// What the fonts of each folder looked like when they were loaded.
  final Map<String, ({String seen, Map<String, String> families})> _loaded = {};
  static int _next = 0;

  /// What every name starts with. It differs each time the shell starts: a
  /// theme file that could write such a name would reach another package's
  /// font, also where the shell draws none.
  static final String _prefix =
      'theme-font-${Random.secure().nextInt(1 << 32).toRadixString(16)}-';

  /// Whether [family] is the engine's name for a font of a package.
  static bool isPackages(String? family) =>
      family != null && family.startsWith(_prefix);

  /// Loads the fonts in [folder], unless they are the ones loaded last, and
  /// gives the name each family goes by in the engine. A font that cannot
  /// be used is skipped, with one log line.
  Future<Map<String, String>> load(String folder) async {
    final files = await _list(folder);
    final seen = [
      for (final (path, stat) in files)
        '$path ${stat.size} ${stat.modified.microsecondsSinceEpoch}',
    ].join('\n');
    final last = _loaded[folder];
    if (last?.seen == seen) return last!.families;

    final families = <String, String>{};
    void skip(String path, Object why) => debugPrint(
      'Theme font $path skipped: '
      '${why is FormatException ? why.message : why}',
    );
    for (final (index, (path, stat)) in files.indexed) {
      if (index >= most) {
        skip(path, 'a theme has at most $most');
        continue;
      }
      if (stat.size > maximumBytes) {
        skip(path, 'larger than 8 MiB');
        continue;
      }
      try {
        final bytes = await File(path).readAsBytes();
        final names = fontFamilies(bytes);
        // The weights of one family go by one name.
        final alias =
            names.map((name) => families[name]).nonNulls.firstOrNull ??
            '$_prefix${_next++}';
        await loadFontFromList(bytes, fontFamily: alias);
        for (final name in names) {
          families[name] = alias;
        }
      } catch (error) {
        skip(path, error);
      }
    }
    _loaded[folder] = (seen: seen, families: Map.unmodifiable(families));
    return _loaded[folder]!.families;
  }

  /// The font files in [folder], by name; a link counts as what it points
  /// to, as in a Nix profile. Nothing below the folder is looked at.
  static Future<List<(String, FileStat)>> _list(String folder) async {
    final files = <(String, FileStat)>[];
    try {
      await for (final entry in Directory(folder).list()) {
        if (!isFont(p.basename(entry.path))) continue;
        final path = await File(entry.path).resolveSymbolicLinks();
        final stat = await FileStat.stat(path);
        if (stat.type == FileSystemEntityType.file) files.add((path, stat));
      }
    } on FileSystemException {
      // No fonts, or one that went away: the next change looks again.
    }
    return files..sort((a, b) => a.$1.compareTo(b.$1));
  }
}

/// The family names a TrueType or OpenType font gives itself. Throws a
/// [FormatException] when [bytes] are not such a font.
Set<String> fontFamilies(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  try {
    // TrueType, OpenType with PostScript outlines, and Apple's TrueType.
    if (!const {
      0x00010000,
      0x4f54544f,
      0x74727565,
    }.contains(data.getUint32(0))) {
      throw const FormatException('not a TrueType or OpenType font');
    }
    final tables = <String, (int, int)>{};
    for (var i = 0; i < data.getUint16(4); i++) {
      final at = 12 + 16 * i;
      final start = data.getUint32(at + 8);
      final length = data.getUint32(at + 12);
      if (start + length > bytes.length) {
        throw const FormatException('cut short');
      }
      tables[latin1.decode(bytes.sublist(at, at + 4))] = (start, length);
    }
    for (final table in ['cmap', 'head', 'hhea', 'maxp', 'name']) {
      if (!tables.containsKey(table)) {
        throw FormatException('it has no $table table');
      }
    }
    final names = <String>{};
    final (name, _) = tables['name']!;
    final strings = name + data.getUint16(name + 4);
    for (var i = 0; i < data.getUint16(name + 2); i++) {
      final at = name + 6 + 12 * i;
      // The family (1), and the one of a font with more than four weights
      // (16), where 1 is the family and weight.
      if (!const {1, 16}.contains(data.getUint16(at + 6))) continue;
      final start = strings + data.getUint16(at + 10);
      final text = bytes.sublist(start, start + data.getUint16(at + 8));
      // Unicode and Windows names are UTF-16, Apple's one byte each.
      final family = data.getUint16(at) == 1
          ? latin1.decode(text)
          : String.fromCharCodes([
              for (var j = 0; j + 1 < text.length; j += 2)
                text[j] << 8 | text[j + 1],
            ]);
      if (family.trim().isNotEmpty) names.add(themeQuote(family.trim()));
    }
    if (names.isEmpty) throw const FormatException('it names no family');
    return names;
  } on RangeError {
    throw const FormatException('cut short');
  }
}

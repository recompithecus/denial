import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show debugPrint;

import 'shell_design_tokens.dart';
import 'shell_state_style.dart' show ShellSurfaces;
import 'shell_theme_codec.dart';
import 'shell_theme_fields.dart';

/// A theme's JSON: `<data dir>/denial/themes/<id>.json`, or `theme.json` in
/// a package `<data dir>/denial/themes/<id>/`:
///
/// ```json
/// {"format": 1, "id": "quiet", "name": "Quiet", "surfaces": "opaque",
///  "icons": {"stroke": 1.75}, "suggests": {"accent": "#c7b7fa"}, "shell": {}, "apps": {}}
/// ```
///
/// `surfaces`, `icons` and `suggests` are the shell's and the apps' alike.
/// `shell` holds [ShellDesignTokens]' fields by their own names; one left
/// out is Denial's. `apps` is the apps' and is not looked at.
abstract final class ShellThemeFile {
  static const int format = 1;
  static const int maximumBytes = 1024 * 1024;

  /// The longest id, in a file's name, a folder's and the settings alike.
  static const int longestId = 64;

  static final RegExp _id = RegExp(r'^[a-z0-9][a-z0-9-]*$');

  /// Whether a file may give the theme [id].
  static bool isId(String id) =>
      id != ShellDesignTokens.denialId &&
      id.length <= longestId &&
      _id.hasMatch(id);

  /// Says once why the theme [id] is not looked for, when it is too long.
  static void sayTooLong(String id) {
    if (id.length > longestId && _tooLong.add(id)) {
      debugPrint(
        'Theme ${themeQuote(id)} refused: an id has at most $longestId '
        'characters, and this one ${id.length}',
      );
    }
  }

  static final Set<String> _tooLong = {};

  /// What the file [text] has for the shell under [id]: its `shell` section,
  /// as JSON, or null without one; what it makes surfaces of; and the accent
  /// it suggests. Throws a [FormatException] when the file is refused.
  static ({Object? shell, ShellSurfaces? surfaces, Color? accent}) parts(
    String text,
    String id,
    List<String> unknown,
  ) {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?>) {
      throw const FormatException('not a JSON object');
    }
    if (json['format'] != format) {
      throw FormatException(
        'format ${themeQuote(json['format'])} is not $format',
      );
    }
    if (json['id'] != id) {
      throw FormatException(
        'id ${themeQuote(json['id'])} is not the file name\'s, $id',
      );
    }
    if (json['name'] case final name
        when json.containsKey('name') && name is! String) {
      throw FormatException('name: expected text, found ${themeQuote(name)}');
    }
    const known = {
      'format',
      'id',
      'name',
      'surfaces',
      'icons',
      'suggests',
      'shell',
      'apps',
    };
    unknown.addAll(
      json.keys.where((key) => !known.contains(key)).map(themeQuote),
    );
    // Their own reader reads them, and refuses them alone.
    if (json['icons'] case final Map<String, Object?> icons) {
      unknown.addAll(
        icons.keys
            .where((key) => key != 'stroke')
            .map((key) => 'icons.${themeQuote(key)}'),
      );
    }
    final shell = json['shell'];
    if (json.containsKey('shell') && shell is! Map<String, Object?>) {
      throw FormatException(
        'shell: expected an object, found ${themeQuote(shell)}',
      );
    }
    final accent = !json.containsKey('suggests')
        ? null
        : ShellThemeReader.readObject<Color?>(
            json['suggests'],
            'suggests',
            unknown,
            (fields) =>
                fields.field('accent', null, const Optional(As.opaqueColor)),
          );
    final surfaces = ShellThemeReader.readObject<ShellSurfaces?>(
      {if (json.containsKey('surfaces')) 'surfaces': json['surfaces']},
      '',
      unknown,
      (fields) => fields.field(
        'surfaces',
        null,
        const Optional(Choice(ShellSurfaces.values)),
      ),
    );
    return (shell: shell, surfaces: surfaces, accent: accent);
  }

  /// The theme [id] that [section] describes. Throws a [FormatException]
  /// naming the first field that is wrong; [unknown] gets the names of
  /// fields this build does not know.
  ///
  /// [surfaces] is the file's own, which stands beside the section.
  /// [families] gives the engine's name for each font family the theme
  /// brings along; a family that is not among them is the system's.
  static ShellDesignTokens tokens(
    Object? section,
    String id,
    List<String> unknown, {
    ShellSurfaces? surfaces,
    Map<String, String> families = const {},
  }) {
    ShellDesignTokens read(
      Map<String, String> families,
      List<String> unknown,
    ) => ShellThemeReader.readObject(
      section,
      'shell',
      unknown,
      (fields) => shellDesignTokens(
        fields,
        ShellDesignTokens.denial,
        id: id,
        surfaces: surfaces,
      ),
      families: families,
    );
    final tokens = read(families, unknown);
    // The same section once more, with nothing of the package's in it.
    return families.isEmpty ? tokens : tokens.besides(read(const {}, []));
  }

  /// The theme file, as JSON, that reads back as [tokens]. Those say nothing
  /// of icons: [iconStroke] is the stroke of the ones beside the file.
  static Map<String, Object?> fileOf(
    ShellDesignTokens tokens, {
    String? name,
    double? iconStroke,
  }) => {
    'format': format,
    'id': tokens.id,
    'name': ?name,
    'surfaces': ?tokens.surfaces?.name,
    if (iconStroke != null) 'icons': {'stroke': iconStroke},
    'shell': sectionOf(tokens),
  };

  /// The `shell` section that reads back as [tokens]: the fields that differ
  /// from Denial's, or every field when [complete].
  static Map<String, Object?> sectionOf(
    ShellDesignTokens tokens, {
    bool complete = false,
  }) {
    final section = _write(tokens);
    if (complete) return section;
    final changed = _changed(section, _write(ShellDesignTokens.denial));
    // Light and dark come together, one of them as Denial has it too.
    if (changed['colors'] case final Map<String, Object?> colors) {
      changed['colors'] = {
        for (final key in const ['light', 'dark'])
          key: colors[key] ?? const <String, Object?>{},
      };
    }
    return changed;
  }

  static Map<String, Object?> _write(ShellDesignTokens tokens) {
    final writer = ShellThemeWriter();
    shellDesignTokens(writer, tokens, id: tokens.id, surfaces: tokens.surfaces);
    return writer.json;
  }

  static Map<String, Object?> _changed(
    Map<String, Object?> json,
    Map<String, Object?> base,
  ) {
    final changed = <String, Object?>{};
    json.forEach((key, value) {
      final from = base[key];
      if (value is Map<String, Object?> && from is Map<String, Object?>) {
        final inner = _changed(value, from);
        if (inner.isNotEmpty) changed[key] = inner;
      } else if (jsonEncode(value) != jsonEncode(from)) {
        changed[key] = value;
      }
    });
    return changed;
  }
}

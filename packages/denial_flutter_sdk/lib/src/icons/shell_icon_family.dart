import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show loadFontFromList;

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'shell_engine_fonts.dart';
import 'shell_icon_drawing.dart';
import 'shell_icon_font.dart';
import 'shell_icon_meanings.dart';

/// One drawing of a theme's, as text: each part a character of [font], drawn
/// over the others at its opacity.
@immutable
class ShellIconGlyph {
  const ShellIconGlyph._(this.font, this.parts);

  final String font;
  final List<({String character, double opacity})> parts;

  /// The style that draws part [index] over a square of [size].
  TextStyle style(int index, double size, Color color) => TextStyle(
    inherit: false,
    fontFamily: font,
    fontSize: size,
    height: 1,
    leadingDistribution: TextLeadingDistribution.even,
    color: parts[index].opacity == 1
        ? color
        : color.withValues(alpha: color.a * parts[index].opacity),
  );
}

/// The icons one theme brings, by meaning. `<meaning>.svg` is the icon,
/// `<meaning>.on.svg` the same one while what it stands for is on.
class ShellIconFamily {
  const ShellIconFamily._(this._glyphs, this.stroke);

  /// Every drawing the shell uses, the ones for on under `<meaning>.on`.
  final Map<String, ShellIconGlyph> _glyphs;

  /// The stroke, in units of the 24 grid: `icons.stroke` in the theme.
  final double stroke;

  /// Denial's own, where a theme gives none.
  static const double denialStroke = 2;

  /// What `icons.stroke` may be. Thinner is lost at 18 pixels, and wider
  /// closes the small gaps.
  static const double thinnest = 0.5;
  static const double widest = 4;

  /// A family that covers less of what the shell draws is left out whole:
  /// half of one beside Denial's own is worse than none.
  static const double leastShare = 0.8;

  /// SVG files, whatever else is beside them.
  static const int mostFiles = 1000;

  /// Entries of any kind, where the walk of the folder ends. A folder is
  /// listed in no fixed order, so one with more is left out whole.
  static const int mostEntries = 10000;

  ShellIconGlyph? glyph(String meaning, {bool on = false}) =>
      _glyphs[on ? '$meaning.on' : meaning];

  /// What the family draws for one of Denial's own, by its meaning.
  ShellIconGlyph? of(IconData icon) {
    final entry = ShellIconMeanings.of(icon);
    return entry == null ? null : glyph(entry.meaning, on: entry.on);
  }
}

/// Reads the families of theme packages, the last one of each kept.
class ShellIconFamilies {
  final Map<String, ({String seen, String? key, ShellIconFamily? family})>
  _read = {};

  /// The name of each font loaded. The engine keeps a font for as long as
  /// the shell runs, so the same drawings are loaded once.
  static final Map<String, String> _fonts = {};

  /// The family of the theme package [folder], from its `icons` folder and
  /// `icons.stroke` in its `theme.json`; null when it has none, or one that
  /// is left out. It is read and drawn on a thread of its own, and each
  /// reason for leaving something out is said once. The same files give the
  /// same family.
  Future<ShellIconFamily?> read(String folder) async {
    final last = _read[folder];
    final seen = last?.seen;
    final (:next, :made, :said) = await Isolate.run(() => _make(folder, seen));
    said.forEach(debugPrint);
    if (next == seen) return last?.family;
    if (made != null && made.key == last?.key) {
      // Written again, and the same.
      _read[folder] = (seen: next, key: made.key, family: last!.family);
      return last.family;
    }
    ShellIconFamily? family;
    if (made case (
      :final glyphs,
      :final stroke,
      :final font,
      :final digest,
      key: _,
    )) {
      var name = _fonts[digest];
      if (name == null) {
        name = ShellEngineFonts.icons(_fonts.length);
        await loadFontFromList(font, fontFamily: name);
        _fonts[digest] = name;
      }
      var next = ShellIconFont.first;
      family = ShellIconFamily._({
        for (final MapEntry(key: meaning, value: opacities) in glyphs.entries)
          meaning: ShellIconGlyph._(name, [
            for (final opacity in opacities)
              (character: String.fromCharCode(next++), opacity: opacity),
          ]),
      }, stroke);
    }
    _read[folder] = (seen: next, key: made?.key, family: family);
    return family;
  }
}

typedef _Made = ({
  Map<String, List<double>> glyphs,
  double stroke,
  Uint8List font,

  /// The outlines alone: the font of two families that differ in no more
  /// than their opacities is the same.
  String digest,

  /// All that is drawn.
  String key,
});

/// Reads `[folder]/icons` unless it still looks as it was last [seen].
Future<({String next, _Made? made, List<String> said})> _make(
  String folder,
  String? seen,
) async {
  final said = <String>[];
  final icons = p.join(folder, 'icons');
  final theme = File(p.join(folder, 'theme.json'));
  final files = <String, ({String path, int size})>{};
  final looks = StringBuffer();
  ({String next, _Made? made, List<String> said}) none([Object? why]) => (
    next: '$looks',
    made: null,
    said: [...said, if (why != null) 'Theme icons in $folder left out: $why'],
  );
  void look(String path, FileStat facts) => looks.write(
    '$path ${facts.size} ${facts.modified.microsecondsSinceEpoch}\n',
  );
  try {
    ({String next, _Made? made, List<String> said}) crowded(String why) {
      looks.write(why);
      return '$looks' == seen ? none() : none(why);
    }

    var entries = 0;
    final found = <String>[];
    // As a stream, which can be left before its end.
    await for (final entry in Directory(icons).list(followLinks: false)) {
      if (++entries > ShellIconFamily.mostEntries) {
        return crowded(
          'more than ${ShellIconFamily.mostEntries} entries in the folder',
        );
      }
      if (p.extension(entry.path) != '.svg') continue;
      if (found.length == ShellIconFamily.mostFiles) {
        return crowded('more than ${ShellIconFamily.mostFiles} icons');
      }
      found.add(entry.path);
    }
    for (final icon in found) {
      final name = p.basename(icon);
      // Through links, as a Nix profile's files are; never a pipe.
      final facts = FileStat.statSync(icon);
      if (facts.type != FileSystemEntityType.file) continue;
      final path = File(icon).resolveSymbolicLinksSync();
      files[name.substring(0, name.length - 4)] = (
        path: path,
        size: facts.size,
      );
    }
    for (final name in files.keys.toList()..sort()) {
      final path = files[name]!.path;
      look('$name $path', FileStat.statSync(path));
    }
    if (files.isEmpty) return none();
    look('theme', theme.statSync());
  } on FileSystemException {
    // No icons, or a folder that went away: the next change looks again.
    looks.clear();
    return none();
  }
  if ('$looks' == seen) return none();

  final double stroke;
  try {
    stroke = _stroke(theme);
  } on FormatException catch (error) {
    return none(error.message);
  }
  ShellIconDrawing? take(String name) {
    final file = files[name];
    if (file == null) return null;
    try {
      if (file.size > ShellIconDrawing.maximumBytes) {
        throw const FormatException('larger than 64 KiB');
      }
      final drawing = ShellIconDrawing.read(File(file.path).readAsBytesSync());
      if (!drawing.isSeen(stroke)) {
        throw const FormatException('it draws nothing, or too faintly');
      }
      return drawing;
    } on FormatException catch (error) {
      said.add('Theme icon $icons/$name.svg skipped: ${error.message}');
    } on FileSystemException catch (error) {
      said.add('Theme icon $icons/$name.svg skipped: $error');
    }
    return null;
  }

  final glyphs = <String, List<double>>{};
  final outlines = <List<List<Offset>>>[];
  void draw(String name, ShellIconDrawing drawing) {
    final parts = drawing.outlines(stroke);
    glyphs[name] = [for (final part in parts) part.opacity];
    outlines.addAll([for (final part in parts) part.outlines]);
  }

  var covered = 0;
  final wanted = ShellIconMeanings.shell;
  for (final MapEntry(key: meaning, value: paired) in wanted.entries) {
    final off = take(meaning);
    final on = paired ? take('$meaning.on') : null;
    // Half of a pair would hide whether the thing is on.
    if (off == null || (paired && on == null)) continue;
    draw(meaning, off);
    if (on != null) draw('$meaning.on', on);
    covered++;
  }
  // Whole numbers, so both readers draw the line at the same file.
  if (covered * 100 < wanted.length * (ShellIconFamily.leastShare * 100)) {
    return none(
      '$covered of the ${wanted.length} the shell draws, and it needs '
      '${(ShellIconFamily.leastShare * 100).round()} %',
    );
  }
  final font = ShellIconFont.of(outlines);
  final digest = '${sha256.convert(font)}';
  final names = [
    for (final MapEntry(key: name, value: opacities) in glyphs.entries)
      '$name ${opacities.join(' ')}',
  ];
  return (
    next: '$looks',
    made: (
      glyphs: glyphs,
      stroke: stroke,
      font: font,
      digest: digest,
      key: '$stroke $digest ${names.join('\n')}',
    ),
    said: said,
  );
}

/// `icons.stroke` of the theme in [file]; Denial's own without one.
double _stroke(File file) {
  final Object? theme;
  try {
    if (!file.existsSync()) return ShellIconFamily.denialStroke;
    if (file.lengthSync() > 1024 * 1024) return ShellIconFamily.denialStroke;
    theme = jsonDecode(file.readAsStringSync());
  } on Exception {
    // The theme's own reader says what is wrong with it.
    return ShellIconFamily.denialStroke;
  }
  final icons = theme is Map ? theme['icons'] : null;
  if (icons == null) return ShellIconFamily.denialStroke;
  if (icons is! Map) throw const FormatException('icons is not an object');
  if (!icons.containsKey('stroke')) return ShellIconFamily.denialStroke;
  final stroke = icons['stroke'];
  if (stroke is! num ||
      stroke < ShellIconFamily.thinnest ||
      stroke > ShellIconFamily.widest) {
    throw const FormatException('icons.stroke is not from 0.5 to 4');
  }
  return stroke.toDouble();
}

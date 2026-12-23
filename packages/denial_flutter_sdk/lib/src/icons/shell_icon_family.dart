import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'shell_icon_drawing.dart';
import 'shell_icon_meanings.dart';

/// The icons one theme brings, by meaning. `<meaning>.svg` is the icon,
/// `<meaning>.on.svg` the same one while what it stands for is on.
class ShellIconFamily {
  const ShellIconFamily._(this._drawings, this.stroke, this.key);

  /// The same for the same files and stroke.
  final String key;

  /// Every drawing the shell uses, the ones for on under `<meaning>.on`.
  final Map<String, ShellIconDrawing> _drawings;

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

  static const int mostFiles = 1000;

  ShellIconDrawing? drawing(String meaning, {bool on = false}) =>
      _drawings[on ? '$meaning.on' : meaning];

  /// What the family draws for one of Denial's own, by its meaning, or by
  /// [meaning] where that drawing stands for two things.
  ShellIconDrawing? of(IconData icon, {String? meaning}) {
    final entry = ShellIconMeanings.of(icon);
    final name = meaning ?? entry?.meaning;
    return name == null ? null : drawing(name, on: entry?.on ?? false);
  }

  /// The family of the theme package [folder], from its `icons` folder and
  /// `icons.stroke` in its `theme.json`; null when it has none, or one that
  /// is left out. The files are read and parsed on a thread of their own, and
  /// each reason for leaving something out is said once.
  static Future<ShellIconFamily?> read(String folder) async {
    final (:drawings, :stroke, :key, :said) = await Isolate.run(
      () => _read(folder),
    );
    said.forEach(debugPrint);
    return drawings == null ? null : ShellIconFamily._(drawings, stroke, key);
  }
}

typedef _Read = ({
  Map<String, ShellIconDrawing>? drawings,
  double stroke,
  String key,
  List<String> said,
});

_Read _read(String folder) {
  final said = <String>[];
  _Read none([String? why]) => (
    drawings: null,
    stroke: 0,
    key: '',
    said: [...said, if (why != null) 'Theme icons in $folder left out: $why'],
  );
  final icons = Directory(p.join(folder, 'icons'));
  if (!icons.existsSync()) return none();
  final names = <String>{};
  var entries = 0;
  try {
    for (final entry in icons.listSync()) {
      if (++entries > ShellIconFamily.mostFiles) {
        return none('more than ${ShellIconFamily.mostFiles} files');
      }
      final name = p.basename(entry.path);
      if (name.endsWith('.svg')) names.add(name.substring(0, name.length - 4));
    }
  } on FileSystemException catch (error) {
    return none('$error');
  }
  final double stroke;
  try {
    stroke = _stroke(File(p.join(folder, 'theme.json')));
  } on FormatException catch (error) {
    return none(error.message);
  }

  final drawings = <String, ShellIconDrawing>{};
  final digests = StringBuffer(stroke);
  ShellIconDrawing? take(String name) {
    if (!names.contains(name)) return null;
    final file = File(p.join(icons.path, '$name.svg'));
    try {
      // Through links, as a Nix profile's files are; never a pipe.
      final facts = file.statSync();
      if (facts.type != FileSystemEntityType.file) return null;
      if (facts.size > ShellIconDrawing.maximumBytes) {
        throw const FormatException('larger than 64 KiB');
      }
      final bytes = file.readAsBytesSync();
      final drawing = ShellIconDrawing.read(bytes);
      digests.write('$name ${sha256.convert(bytes)}');
      return drawing;
    } on FormatException catch (error) {
      said.add('Theme icon ${file.path} skipped: ${error.message}');
    } on FileSystemException catch (error) {
      said.add('Theme icon ${file.path} skipped: $error');
    }
    return null;
  }

  var covered = 0;
  final wanted = ShellIconMeanings.shell;
  for (final MapEntry(key: meaning, value: paired) in wanted.entries) {
    final off = take(meaning);
    final on = paired ? take('$meaning.on') : null;
    // Half of a pair would hide whether the thing is on.
    if (off == null || (paired && on == null)) continue;
    drawings[meaning] = off;
    if (on != null) drawings['$meaning.on'] = on;
    covered++;
  }
  // Whole numbers, so both readers draw the line at the same file.
  if (covered * 100 < wanted.length * (ShellIconFamily.leastShare * 100)) {
    return none(
      '$covered of the ${wanted.length} the shell draws, and it needs '
      '${(ShellIconFamily.leastShare * 100).round()} %',
    );
  }
  return (
    drawings: drawings,
    stroke: stroke,
    key: sha256.convert(utf8.encode(digests.toString())).toString(),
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

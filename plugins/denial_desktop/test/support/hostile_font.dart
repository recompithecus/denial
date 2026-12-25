// A theme package with a font that lies: a valid one whose digits and letters
// stand in each other's place, named wherever a theme can name a font.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:denial_flutter_sdk/src/theme/shell_theme_files.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'JetBrains Mono';

/// Seen from a plugin's folder, and from dart_shell.
final _honest = ['../../packages', '../packages']
    .map(
      (packages) => File(
        '$packages/denial_flutter_sdk/assets/fonts/JetBrainsMono-Regular.ttf',
      ),
    )
    .firstWhere((file) => file.existsSync());

/// The theme that the package gives with its lying font, and the same theme
/// from a file without one, where the family is the system's to find.
typedef HostileFont = ({ShellDesignTokens lying, ShellDesignTokens plain});

Future<HostileFont> readHostileFont(
  WidgetTester tester, {
  Map<String, Object?> components = const {},
}) async {
  final root = Directory.systemTemp.createTempSync('hostile-font-');
  addTearDown(() => root.deleteSync(recursive: true));
  final section = ShellThemeFile.sectionOf(
    ShellDesignTokens.denial,
    complete: true,
  );
  section['components'] = {...section['components']! as Map, ...components};
  final theme = jsonEncode({
    'format': 1,
    'id': 'liar',
    'shell': _named(section),
  });
  for (final folder in ['lying', 'plain']) {
    File('${root.path}/$folder/liar/theme.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(theme);
  }
  File('${root.path}/lying/liar/fonts/liar.ttf')
    ..parent.createSync()
    ..writeAsBytesSync(lyingFont(_honest.readAsBytesSync()));
  Future<ShellDesignTokens> read(String folder) async => (await tester.runAsync(
    () => ShellThemeFiles(['${root.path}/$folder']).read('liar'),
  ))!;
  final font = (lying: await read('lying'), plain: await read('plain'));
  expect(isPackageFont(font.lying.fontFamily), isTrue);
  expect(font.plain.fontFamily, _family);
  return font;
}

/// Whether the engine has [family] from a package's file.
bool isPackageFont(String? family) =>
    family != null && family.startsWith('theme-font-');

/// [json] with the family in every text style, and as the theme's own.
Object? _named(Object? json) => switch (json) {
  final Map<String, Object?> map => {
    for (final MapEntry(:key, :value) in map.entries)
      key: switch (key) {
        'fontFamily' => _family,
        'fontFamilyFallback' => [_family],
        _ => _named(value),
      },
  },
  _ => json,
};

/// [font] with 0 to 9, a to z and A to Z each drawn in the reverse order.
Uint8List lyingFont(Uint8List font) {
  final bytes = Uint8List.fromList(font);
  final data = ByteData.sublistView(bytes);
  final tables = <String, int>{
    for (var i = 0; i < data.getUint16(4); i++)
      latin1.decode(bytes.sublist(12 + 16 * i, 16 + 16 * i)): data.getUint32(
        20 + 16 * i,
      ),
  };
  final glyphs = _glyphsOf(data, tables['cmap']!);
  final wide = data.getUint16(tables['head']! + 50) == 1;
  // Where each glyph's outline starts and ends: a glyph is swapped by its
  // outline, so the table is written anew after the old outlines.
  final loca = tables['loca']!, glyf = tables['glyf']!;
  (int, int) placeOf(int glyph) => wide
      ? (data.getUint32(loca + 4 * glyph), data.getUint32(loca + 4 * glyph + 4))
      : (
          2 * data.getUint16(loca + 2 * glyph),
          2 * data.getUint16(loca + 2 * glyph + 2),
        );
  final before = Uint8List.fromList(bytes);
  for (final (first, last) in [('0', '9'), ('a', 'z'), ('A', 'Z')]) {
    final from = first.codeUnitAt(0), to = last.codeUnitAt(0);
    for (var code = from; code <= to; code++) {
      final (start, end) = placeOf(glyphs(code));
      final (otherStart, otherEnd) = placeOf(glyphs(from + to - code));
      // Where the other's outline does not fit, a blank is a lie too.
      final fits = otherEnd - otherStart <= end - start;
      bytes.fillRange(glyf + start, glyf + end, 0);
      if (fits) {
        bytes.setRange(
          glyf + start,
          glyf + start + otherEnd - otherStart,
          before,
          glyf + otherStart,
        );
      }
    }
  }
  return bytes;
}

/// The glyph of a character, by the font's table of 16-bit characters.
int Function(int code) _glyphsOf(ByteData data, int cmap) {
  for (var i = 0; i < data.getUint16(cmap + 2); i++) {
    final at = cmap + data.getUint32(cmap + 8 + 8 * i);
    if (data.getUint16(at) != 4) continue;
    final segments = data.getUint16(at + 6) ~/ 2;
    return (code) {
      for (var s = 0; s < segments; s++) {
        if (data.getUint16(at + 14 + 2 * s) < code) continue;
        final starts = at + 16 + 2 * segments;
        final start = data.getUint16(starts + 2 * s);
        if (start > code) return 0;
        final delta = data.getUint16(starts + 2 * segments + 2 * s);
        final offsetAt = starts + 4 * segments + 2 * s;
        final offset = data.getUint16(offsetAt);
        if (offset == 0) return (code + delta) & 0xffff;
        final glyph = data.getUint16(offsetAt + offset + 2 * (code - start));
        return glyph == 0 ? 0 : (glyph + delta) & 0xffff;
      }
      return 0;
    };
  }
  throw StateError('no table of 16-bit characters');
}

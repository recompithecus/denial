import 'dart:convert';
import 'dart:ui' as ui;

import 'package:denial_quota/src/quota_glyphs.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// A tile's icon comes from a font. A font that is not in the bundle, or a
// glyph that is not in the font, draws an empty box and no error.

/// Loads the family [glyph] names from the bundle, as an app does at start.
Future<void> _load(IconData glyph) async {
  final family = 'packages/${glyph.fontPackage}/${glyph.fontFamily}';
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  final entry = manifest.cast<Map<String, Object?>>().singleWhere(
    // The plugin's own bundle leaves the package out of the name.
    (entry) => entry['family'] == family || entry['family'] == glyph.fontFamily,
  );
  final loader = FontLoader(family);
  for (final font in entry['fonts']! as List) {
    loader.addFont(rootBundle.load((font as Map)['asset'] as String));
  }
  await loader.load();
}

/// How many of 100 columns through the middle of the bar are inked.
Future<int> _filled(WidgetTester tester, double remaining) async {
  const board = ValueKey('board');
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: board,
          child: Icon(
            quotaLevelGlyph(remaining),
            size: 375,
            color: const Color(0xffffffff),
          ),
        ),
      ),
    ),
  );
  final image = await tester
      .renderObject<RenderRepaintBoundary>(find.byKey(board))
      .toImage();
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  expect((image.width, image.height), (375, 375));
  bool inked(double x, double y) =>
      bytes.getUint8(((y * 10).round() * 375 + (x * 10).round()) * 4 + 3) > 127;
  // The letters are there: the A's left foot, the I, and air between them.
  expect(inked(9, 19), isTrue);
  expect(inked(28.6, 11), isTrue);
  expect(inked(25.4, 11), isFalse);
  var filled = 0;
  for (var column = 0; column < 100; column++) {
    if (inked(3 + 31.5 * (column + 0.5) / 100, 32)) filled++;
  }
  return filled;
}

void main() {
  testWidgets('the bundled font draws each level', (tester) async {
    await tester.runAsync(() async {
      await _load(quotaLevelGlyph(0));
      for (final (remaining, inked) in const [
        (0.0, 0),
        (1.0, 5),
        (17.0, 15),
        (62.0, 60),
        (99.0, 95),
        (100.0, 100),
      ]) {
        expect(
          await _filled(tester, remaining),
          closeTo(inked, 1),
          reason: '$remaining',
        );
      }
    });
  });
}

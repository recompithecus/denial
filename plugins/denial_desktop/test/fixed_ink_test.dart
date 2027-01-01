// The drawer writes in light ink, as home does over the wallpaper. With
// nothing to blur behind it, it lies on the theme's own dark ground, and a
// theme may make that any colour: every name, word and icon of it is read
// there, with a search in its field and without.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/osk_board.dart' show tokensOf;
import 'support/painted_ink.dart';
import 'support/protected_scenes.dart';
import 'support/surface_scenes.dart';

void main() {
  setUpAll(() async {
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: 'Real');
  });
  final drawer = surfaceScenes.firstWhere((scene) => scene.name == 'drawer');
  final packages = {
    'a white ground': packageScheme('#ffffff', '#000000'),
    'a black ground': packageScheme('#000000', '#ffffff'),
    'a grey ground': packageScheme('#8c8c8c', '#000000'),
  };
  for (final MapEntry(key: name, value: section) in packages.entries) {
    for (final query in ['', 'fire']) {
      testWidgets('$name, ${query.isEmpty ? 'at rest' : 'searching'}', (
        tester,
      ) async {
        final tokens = tokensOf(section).withSurfaces(ShellSurfaces.opaque);
        await pumpSurface(
          tester,
          drawer,
          surfacePortrait,
          tokens,
          face: 'Real',
          colors: tokens.colors.dark,
          backdrop: const Color(0xff101319),
        );
        if (query.isNotEmpty) {
          await tester.enterText(find.byType(EditableText), query);
        }
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        while (tester.takeException() != null) {}
        expect(find.textContaining('Fire', findRichText: true), findsWidgets);
        final faults = await unreadInks(
          tester,
          find.byKey(surfaceBoard),
          everything: true,
        );
        expect(faults, isEmpty);
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      });
    }
  }
}

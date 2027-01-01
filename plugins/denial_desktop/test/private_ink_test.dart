// "Hide 1 detail" stands on the warning colour, which a theme may set to any
// that reads on its cards: its word and icon are read there, at rest and under
// a finger, light and dark, and so are the shield, "Not now" and "Undo".
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capture_scenes.dart';
import 'support/hostile_font.dart';
import 'support/painted_ink.dart';
import 'support/surface_scenes.dart';

/// Cards of [card] with [ink] on them, and a warning in [tone], both ways.
ShellDesignTokens _tokens(String card, String ink, String tone) {
  final colors = {
    for (final name in ShellColorScheme.dark.textSurfaces.keys) name: card,
    for (final name in const [
      'textPrimary',
      'panelText',
      'textSecondary',
      'textTertiary',
      'performanceBad',
    ])
      name: ink,
    'performanceWarning': tone,
  };
  return ShellThemeFile.tokens(
    {
      'colors': {'light': colors, 'dark': colors},
    },
    'warning',
    [],
  ).withSurfaces(ShellSurfaces.opaque);
}

void main() {
  setUpAll(() async {
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: 'Real');
  });
  final themes = {
    'a white warning': _tokens('#14171d', '#f4eff4', '#ffffff'),
    'a grey warning on dark': _tokens('#14171d', '#f4eff4', '#777777'),
    'a black warning': _tokens('#ffffff', '#1b1b1b', '#000000'),
    'a grey warning on white': _tokens('#ffffff', '#1b1b1b', '#8a8a8a'),
    'Denial': ShellDesignTokens.denial,
  };
  for (final MapEntry(key: name, value: tokens) in themes.entries) {
    for (final light in [false, true]) {
      for (final hidden in [false, true]) {
        testWidgets(
          '$name, ${light ? 'light' : 'dark'}, ${hidden ? 'hidden' : 'found'}',
          (tester) async {
            await pumpSurface(
              tester,
              privateCaptureScene(hidden: hidden),
              const Size(608, 1344),
              tokens,
              face: 'Real',
              colors: light ? tokens.colors.light : tokens.colors.dark,
            );
            Future<void> read(String state) async => expect(
              await unreadInks(tester, find.byKey(surfaceBoard)),
              isEmpty,
              reason: state,
            );
            await read('at rest');
            for (final word in [
              if (hidden) 'Undo' else ...['Not now', 'Hide 1 detail'],
            ]) {
              final finger = await tester.startGesture(
                tester.getCenter(find.text(word)),
              );
              await tester.pump(const Duration(milliseconds: 200));
              await read('$word pressed');
              await finger.cancel();
              await tester.pump(const Duration(milliseconds: 200));
            }
            await settleSurface(tester);
            while (tester.takeException() != null) {}
          },
        );
      }
    }
  }

  for (final hidden in [false, true]) {
    testWidgets(
      'nothing of it is a package\'s, ${hidden ? 'hidden' : 'found'}',
      (tester) async {
        final font = await readHostileFont(tester);
        await pumpSurface(
          tester,
          privateCaptureScene(hidden: hidden),
          const Size(608, 1344),
          font.lying,
        );
        final texts = tester.widgetList<RichText>(find.byType(RichText));
        expect(texts.length, greaterThan(4));
        for (final text in texts) {
          final style = text.text.style;
          expect(
            [
              style?.fontFamily,
              ...?style?.fontFamilyFallback,
            ].where(isPackageFont),
            isEmpty,
            reason: text.text.toPlainText(),
          );
        }
        if (!hidden) {
          for (final icon in [
            Icons.gpp_maybe_outlined,
            Icons.visibility_off_outlined,
          ]) {
            expect(
              find.byWidgetPredicate(
                (widget) => widget is ShellBuiltInIcon && widget.icon == icon,
              ),
              findsOneWidget,
            );
          }
        }
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      },
    );
  }
}

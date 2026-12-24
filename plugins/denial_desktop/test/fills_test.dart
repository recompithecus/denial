// What a theme file may set and what the shell writes on it: every word, icon
// and field of the surfaces someone unlocks, types, confirms or switches off
// on, under the strongest fills a file that is accepted can give, measured
// where it is painted (support/painted_ink.dart).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart' show ShellMediaColors;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/floating_scenes.dart';
import 'support/osk_board.dart';
import 'support/surface_scenes.dart';
import 'support/painted_ink.dart';
import 'support/protected_scenes.dart';

/// The pixels of [rect] on the board.
Future<List<Color>> _look(WidgetTester tester, Rect rect) async {
  final board = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(surfaceBoard),
  );
  final at = rect.shift(-board.localToGlobal(Offset.zero));
  return (await tester.runAsync(() async {
    final image = await board.toImage();
    final pixels = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    final colors = [
      for (var y = at.top.ceil(); y < at.bottom.floor(); y++)
        for (var x = at.left.ceil(); x < at.right.floor(); x++)
          Color.fromARGB(
            255,
            pixels.getUint8((y * image.width + x) * 4),
            pixels.getUint8((y * image.width + x) * 4 + 1),
            pixels.getUint8((y * image.width + x) * 4 + 2),
          ),
    ];
    image.dispose();
    return colors;
  }))!;
}

/// Whether [key], now on, looks as it did while it was [off]: no point of it
/// has changed enough to see, in tone or in hue.
Future<bool> _sameAs(
  WidgetTester tester,
  OskBoard board,
  String key,
  List<Color> off,
) async {
  final on = await _look(tester, board.rectOf(key));
  for (var at = 0; at < off.length && at < on.length; at++) {
    final apart =
        (on[at].r - off[at].r).abs() +
        (on[at].g - off[at].g).abs() +
        (on[at].b - off[at].b).abs();
    if (apart >= 0.2) return false;
  }
  return true;
}

/// The accents over a held letter: what is wrong when the picked one cannot
/// be told from the others.
Future<String?> _picked(WidgetTester tester) async {
  final cells = [
    for (final letter in ['é', 'è', 'ê', 'ë'])
      for (final shown in [letter, letter.toUpperCase()])
        ...find.text(shown).evaluate(),
  ];
  if (cells.length < 3) return 'only ${cells.length} accents show';
  final fills = <Color>[];
  final board = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(surfaceBoard),
  );
  await tester.runAsync(() async {
    final image = await board.toImage();
    final pixels = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    for (final cell in cells) {
      final box = cell.renderObject! as RenderBox;
      // Beside the letter, on what it lies on.
      final at = MatrixUtils.transformPoint(
        box.getTransformTo(board),
        Offset(-3, box.size.height / 2),
      );
      final byte = (at.dy.floor() * image.width + at.dx.floor()) * 4;
      fills.add(
        Color.fromARGB(
          255,
          pixels.getUint8(byte),
          pixels.getUint8(byte + 1),
          pixels.getUint8(byte + 2),
        ),
      );
    }
    image.dispose();
  });
  // The most any two of them differ by: all but one lie on the same.
  var apart = 1.0;
  for (final one in fills) {
    for (final other in fills) {
      apart = math.max(apart, shellContrast(one, other));
    }
  }
  return apart >= 1.2
      ? null
      : 'the picked accent is ${apart.toStringAsFixed(2)} from the rest';
}

void main() {
  setUpAll(() async {
    // A face with room round its strokes, not the test font's squares.
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: 'Real');
  });
  for (final MapEntry(key: name, value: (scene, size, before))
      in protectedSurfaces.entries) {
    for (final MapEntry(key: package, value: (section, accent))
        in protectedPackages.entries) {
      testWidgets('$name can be read: $package', (tester) async {
        // Opaque: what shows through a panel is the user's to set.
        final tokens = tokensOf(section).withSurfaces(ShellSurfaces.opaque);
        await pumpSurface(
          tester,
          (
            name: scene.name,
            overrides: scene.overrides,
            then: scene.then,
            build: (size, props) => Builder(
              builder: (context) => ShellTheme(
                data: accent == null
                    ? context.shellTheme
                    : context.shellTheme.copyWith(accent: accent),
                child: scene.build(size, props),
              ),
            ),
          ),
          size,
          tokens,
          face: 'Real',
          colors: tokens.colors.dark,
          backdrop: const Color(0xff101319),
        );
        await before?.call(tester);
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        while (tester.takeException() != null) {}
        final faults = await unreadInks(
          tester,
          find.byKey(surfaceBoard),
          // The strip has no scope: nobody unlocks there.
          everything: name.contains('strip'),
          // The letter that is held lies under its accents.
          only: name.contains('accents')
              ? (thing) => thing.toLowerCase() != 'e'
              : null,
          // Over the lightest wallpaper the letters under a digit and an empty
          // dot are at Denial's own 2.7 and 2.5, on its own dim.
          least: name.endsWith(' pad') ? 2.5 : 3,
        );
        await settleSurface(tester);
        while (tester.takeException() != null) {}
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }

  testWidgets(
    'the way from an app\'s PIN to its password is in the keys\' ink',
    (tester) async {
      for (final tokens in [
        ShellDesignTokens.denial,
        for (final (section, _) in protectedPackages.values) tokensOf(section),
      ]) {
        for (final colors in [tokens.colors.dark, tokens.colors.light]) {
          await pumpSurface(
            tester,
            verificationScene(pinLength: 6),
            protectedPhone,
            tokens,
            colors: colors,
          );
          while (tester.takeException() != null) {}
          final digit = tester.widget<Text>(find.text('5')).style!.color;
          final link = tester.widget<Text>(find.text('Use password'));
          expect(link.style!.color, digit);
          expect(digit, ShellMediaColors.lightForeground);
          await settleSurface(tester);
          while (tester.takeException() != null) {}
        }
      }
    },
  );

  for (final shape in ShellKeyboardShape.values) {
    testWidgets('the ${shape.name} keyboard can be read under every fill', (
      tester,
    ) async {
      final board = OskBoard(tester, protectedPhone);
      final faults = <String>[];
      for (final MapEntry(key: package, value: (section, accent))
          in protectedPackages.entries) {
        final tokens = tokensOf({
          ...section,
          'fontFamily': 'Real',
          'components': {'keyboard': shape.name},
        });
        await board.show(
          tokens,
          colors: tokens.colors.dark,
          shortcuts: true,
          language: true,
          fresh: true,
          editor: oskEditor,
          around: (child) => Builder(
            builder: (context) => ShellTheme(
              data: accent == null
                  ? context.shellTheme
                  : context.shellTheme.copyWith(accent: accent),
              child: RepaintBoundary(
                key: surfaceBoard,
                // The sheet, which the panel round the keyboard draws.
                child: ColoredBox(
                  color: context.shellColors.panelBackground,
                  child: child,
                ),
              ),
            ),
          ),
        );
        // On: the accent on the caps.
        bool there(String key) => board.drawn.any((cap) => cap.label == key);
        final held = ['Control', 'Alt', 'Super'].where(there).toList();
        expect(held, isNotEmpty);
        final off = {
          for (final key in held) key: await _look(tester, board.rectOf(key)),
        };
        for (final key in [...held, 'Shift']) {
          await board.tap(key);
        }
        expect(board.drawn.where((cap) => cap.on), isNotEmpty);
        faults.addAll([
          for (final key in held)
            if (await _sameAs(tester, board, key, off[key]!))
              '$package: $key looks the same on and off',
        ]);
        await board.rest();
        faults.addAll([
          for (final fault in await unreadInks(
            tester,
            find.byKey(surfaceBoard),
          ))
            '$package, keys on: $fault',
        ]);
        for (final key in held) {
          await board.tap(key);
        }
        await board.tap(there('H') ? 'H' : 'h');
        if (board.asked.isNotEmpty) {
          await board.answer(suggestions: ['help', 'here']);
        }
        final finger = await tester.startGesture(
          board.rectOf(there('G') ? 'G' : 'g').center,
        );
        await tester.pump(const Duration(milliseconds: 60));
        faults.addAll([
          for (final fault in await unreadInks(
            tester,
            find.byKey(surfaceBoard),
          ))
            // The held key's own cap lies under the balloon that shows it.
            if (!fault.toLowerCase().startsWith('"g"')) '$package: $fault',
        ]);
        await finger.up();
        await board.rest();
        // The space bar under a finger, with the layout's name on it.
        final space = await tester.startGesture(board.rectOf('Space').center);
        await tester.pump(const Duration(milliseconds: 60));
        faults.addAll([
          for (final fault in await unreadInks(
            tester,
            find.byKey(surfaceBoard),
            everything: true,
            only: (name) => name.startsWith('English'),
          ))
            '$package, space held: $fault',
        ]);
        await space.up();
        await board.rest();
        // The accents of a held letter, and the one a finger slid to.
        final accents = await tester.startGesture(
          board.rectOf(there('E') ? 'E' : 'e').center,
        );
        await tester.pump(const Duration(milliseconds: 700));
        await accents.moveBy(const Offset(60, 0));
        await tester.pump(const Duration(milliseconds: 300));
        faults.addAll([
          for (final fault in await unreadInks(
            tester,
            find.byKey(surfaceBoard),
            everything: true,
            only: (name) => 'éèêëÉÈÊË'.contains(name),
          ))
            '$package, accents: $fault',
          if (await _picked(tester) case final fault?)
            '$package, accents: $fault',
        ]);
        await accents.up();
        await board.rest();
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  test('plain Denial keeps every colour of its own', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      for (final accent in [
        lostAccent,
        const Color(0xfff4eff4),
        colors.background,
      ]) {
        final theme = ShellThemeData(colors: colors, accent: accent);
        const clear = Color(0x10808080);
        expect(theme.accentInk, theme.accent);
        expect(theme.caret, theme.accent);
        expect(theme.inactiveInk, colors.glyphInactive);
        expect(theme.inkOn(clear, [colors.background]), clear);
        expect(theme.tintUnder(clear, [clear], colors.background), clear);
        expect(
          theme.selectionOn(clear, ink: clear, field: colors.background),
          clear,
        );
      }
    }
  });

  test('a suggested accent is an ink that can be read, near its own hue', () {
    for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
      for (final accent in [
        lostAccent,
        const Color(0xffffffff),
        colors.background,
      ]) {
        final ink = shellAccentInk(accent, colors);
        for (final surface in colors.textSurfaces.values) {
          expect(
            shellDrawnContrast(ink, surface.withValues(alpha: 1)),
            greaterThanOrEqualTo(3),
          );
        }
      }
    }
    // One that can be read stays as it was suggested.
    const lilac = Color(0xffc7b7fa);
    expect(shellAccentInk(lilac, ShellColorScheme.dark), lilac);
  });

  // Light keys on black under a light theme, whose pad does not say so.
  testWidgets('a pad in an ink its theme\'s background is not for', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      surfaceScenes.firstWhere((scene) => scene.name == 'pinpad'),
      protectedPhone,
      tokensOf({
        'closing': {'words': true},
      }),
      colors: ShellColorScheme.light,
    );
    final letters = tester.widget<Text>(find.text('ABC')).style!.color!;
    expect(
      shellDrawnContrast(letters, const Color(0xff000000)),
      greaterThanOrEqualTo(3),
    );
    await settleSurface(tester);
  });
}

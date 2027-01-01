// No theme package draws a control that someone needs to unlock, to type or
// to confirm who they are. Under packages whose icons are blank, faint or
// swapped, each of those controls is drawn as without a package, to the
// pixel, and with its own glyph: Denial's Material one, or Denial's line icon
// in a theme of that kind.
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/platform.dart';

import 'support/floating_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/hostile_icons.dart';
import 'support/osk_board.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _phone = Size(608, 1344);

SurfaceScene _under(ShellIconFamily? family, SurfaceScene scene) => (
  name: scene.name,
  overrides: scene.overrides,
  build: (size, props) =>
      ShellIconScope(family: family, child: scene.build(size, props)),
  then: scene.then,
);

/// The scene with digits typed, which brings the delete key, and the SIM's
/// confirm.
SurfaceScene _typed(SurfaceScene scene) => (
  name: scene.name,
  overrides: scene.overrides,
  build: scene.build,
  then: (tester, size, props) async {
    await scene.then!(tester, size, props);
    for (final digit in digitKeys().take(4).toList()) {
      await tester.tapAt(rectOf(digit).center);
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
  },
);

/// Each way in, its scene, and how many built-in icons its controls have.
final _ways = <String, (SurfaceScene, Size, int)>{
  'the PIN pad': (_typed(pinScene()), _phone, 1),
  'the SIM pad': (_typed(pinScene(sim: true)), _phone, 2),
  'the phone\'s password': (pinScene(password: true), _phone, 1),
  'the desk\'s password': (
    flowScenes.firstWhere((it) => it.scene.name == 'lock-desktop').scene,
    const Size(1280, 800),
    2,
  ),
  'an app\'s password': (verificationScene(), _phone, 1),
  'an app\'s PIN': (_typed(verificationScene(pinLength: 6)), _phone, 1),
};

void main() {
  for (final glyphs in ShellGlyphShape.values) {
    final tokens = ShellDesignTokens(
      id: 'hostile',
      components: ShellComponentTokens(glyphs: glyphs),
    );
    for (final MapEntry(key: way, value: (scene, size, count))
        in _ways.entries) {
      testWidgets('$way, ${glyphs.name} glyphs', (tester) async {
        Future<Map<Rect, List<int>>> draw(ShellIconFamily? family) async {
          await pumpSurface(tester, _under(family, scene), size, tokens);
          while (tester.takeException() != null) {}
          expect(builtInIcons(), hasLength(count));
          expect(
            foreignGlyphs(tester, lines: glyphs == ShellGlyphShape.bare),
            isEmpty,
          );
          expect(themedInControls(), isEmpty);
          final pixels = await pixelsIn(
            tester,
            tester.renderObject(find.byKey(surfaceBoard)),
            builtInIcons().keys,
          );
          await settleSurface(tester);
          while (tester.takeException() != null) {}
          return pixels;
        }

        final own = await draw(null);
        for (final pixels in own.values) {
          expect(pixels.toSet().length, greaterThan(1), reason: 'blank');
        }
        for (final name in hostileIcons.keys) {
          final family = await readHostile(tester, name);
          expect(
            mapEquals(_flat(await draw(family)), _flat(own)),
            isTrue,
            reason: name,
          );
        }
      });
    }
  }

  for (final shape in ShellKeyboardShape.values) {
    testWidgets('every key of the ${shape.name} keyboard', (tester) async {
      final board = OskBoard(tester, _phone);
      const edge = ValueKey('board');
      Future<List<int>> draw(
        ShellIconFamily? family,
        DenialTextInputEnterAction action,
        List<String> path,
      ) async {
        await board.show(
          shapeTokens(shape),
          shortcuts: true,
          language: true,
          fresh: true,
          editor: DenialTextInputState(
            active: true,
            inputPanelVisible: true,
            legacy: false,
            contentHint: 0,
            contentPurpose: 0,
            enterAction: action,
          ),
          around: (child) => ShellIconScope(
            family: family,
            child: RepaintBoundary(key: edge, child: child),
          ),
        );
        for (final key in path) {
          await board.tap(key);
        }
        await board.rest();
        expect(
          foreignGlyphs(tester, lines: shape == ShellKeyboardShape.flat),
          isEmpty,
        );
        expect(
          find.descendant(
            of: find.byType(ShellOskPanel),
            matching: find.byWidgetPredicate(
              (widget) => widget is ShellIcon || widget is ShellMeaningIcon,
            ),
          ),
          findsNothing,
        );
        final box = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(edge),
        );
        return (await pixelsIn(tester, box, [
          Offset.zero & box.size,
        ])).values.single;
      }

      final families = {
        for (final name in hostileIcons.keys)
          name: await readHostile(tester, name),
      };
      for (final (action, path) in [
        for (final action in DenialTextInputEnterAction.values)
          (action, const <String>[]),
        (DenialTextInputEnterAction.standard, const ['Shift', 'Shift']),
        (DenialTextInputEnterAction.standard, const ['Numbers and symbols']),
      ]) {
        final own = await draw(null, action, path);
        for (final MapEntry(key: name, value: family) in families.entries) {
          expect(
            listEquals(await draw(family, action, path), own),
            isTrue,
            reason: '$name, ${action.name}, $path',
          );
        }
      }
    });
  }

  testWidgets('those packages do change an icon that only informs', (
    tester,
  ) async {
    Future<List<int>> draw(ShellIconFamily? family) async {
      await pumpSurface(
        tester,
        _under(family, pinScene()),
        _phone,
        ShellDesignTokens.denial,
      );
      while (tester.takeException() != null) {}
      final pixels = await pixelsIn(
        tester,
        tester.renderObject(find.byKey(surfaceBoard)),
        [Offset.zero & _phone],
      );
      await settleSurface(tester);
      while (tester.takeException() != null) {}
      return pixels.values.single;
    }

    final own = await draw(null);
    for (final name in hostileIcons.keys) {
      expect(
        listEquals(await draw(await readHostile(tester, name)), own),
        isFalse,
        reason: name,
      );
    }
  });
}

Map<String, String> _flat(Map<Rect, List<int>> pixels) => {
  for (final MapEntry(:key, :value) in pixels.entries) '$key': value.join(','),
};

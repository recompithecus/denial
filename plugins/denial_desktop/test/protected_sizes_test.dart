// Every number a theme file may hold, at the least and at the most that the
// shell accepts, on each surface that someone unlocks, types or confirms
// with, on a small phone and on a tall one: each control is still there,
// inside the window, no smaller than Denial draws it or than a finger needs,
// and its words are tall enough to read.
import 'dart:math' as math;

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MenuItemButton;

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/pin_reach.dart';
import 'support/file_sizes.dart';
import 'support/protected_scenes.dart';
import 'support/setup_scenes.dart';
import 'support/surface_scenes.dart';

const _sizes = [Size(360, 640), Size(608, 1344)];

/// The least a word measures from top to bottom.
const _leastWords = 8.0;

SurfaceScene _named(List<({SurfaceScene scene, Size size})> scenes, String n) =>
    scenes.firstWhere((it) => it.scene.name == n).scene;

final _scenes = <String, SurfaceScene>{
  'the PIN pad': pinScene(),
  'the SIM pad': pinScene(sim: true),
  'the password': pinScene(password: true),
  'an app\'s PIN': verificationScene(pinLength: 6),
  'an app\'s password': verificationScene(),
  'setup': _named(flowScenes, 'setup'),
  // The greeting has nothing to press.
  for (final page in SetupPage.values)
    if (page != SetupPage.greeting) 'setup, ${page.name}': setupScene(page),
  'the hold menu': removable(
    surfaceScenes.firstWhere((it) => it.name == 'home-hold'),
  ),
  'an app\'s menu': removable(_named(deskScenes, 'app-menu')),
  'the power menu': _named(deskScenes, 'power-menu'),
  'Wi-Fi': _named(floatingScenes, 'wifi-dialog'),
  'Bluetooth': _named(floatingScenes, 'bluetooth-dialog'),
  'a prompt': protectedSurfaces['a prompt on the phone']!.$1,
  'the outlined keyboard': keyboardScene(ShellKeyboardShape.outlined),
  'the flat keyboard': keyboardScene(ShellKeyboardShape.flat),
};

/// The controls on the screen by what they are called, and the words and
/// icons in them.
typedef _Controls = Map<String, ({Element element, Rect rect, double words})>;

Rect _at(Element element) {
  final box = element.renderObject! as RenderBox;
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

/// The words in [row].
String _words(Element row) {
  final words = StringBuffer();
  void read(Element inside) {
    if (inside.widget case RichText(:final text)) {
      words.write(text.toPlainText());
    }
    inside.visitChildren(read);
  }

  row.visitChildren(read);
  return '$words';
}

/// Those below a [ShellTrustedControls], and each row of a menu.
_Controls _controls() {
  final found = <String, ({Element element, Rect rect, double words})>{};
  final buttons = find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        (widget.properties.label ?? '').isNotEmpty,
  );
  // A row of the desktop's menus says its name by its words alone.
  final rows = find.byType(MenuItemButton);
  for (final element in [...buttons.evaluate(), ...rows.evaluate()]) {
    var covered = element.widget is MenuItemButton;
    element.visitAncestorElements((above) {
      covered =
          covered ||
          above.widget is ShellTrustedControls ||
          const {'_MenuRow'}.contains('${above.widget.runtimeType}');
      return !covered;
    });
    if (!covered) continue;
    var words = double.infinity;
    void read(Element inside) {
      final widget = inside.widget;
      if (widget is RichText || widget is ShellBuiltInIcon) {
        words = math.min(words, _at(inside).height);
      }
      if (widget is RichText) {
        // What sticks out of the control is cut, or lies on the next one.
        final at = _at(inside);
        final room = _at(element).inflate(0.5);
        if (at.top < room.top || at.bottom > room.bottom) words = 0;
      }
      if (widget is! ShellBuiltInIcon) inside.visitChildren(read);
    }

    element.visitChildren(read);
    final name = switch (element.widget) {
      Semantics(:final properties) => properties.label!,
      _ => _words(element),
    };
    found[name] = (element: element, rect: _at(element), words: words);
  }
  return found;
}

final _own = <(String, Size), _Controls>{};

Future<_Controls> _shown(
  WidgetTester tester,
  String scene,
  Size size,
  ShellDesignTokens tokens,
) async {
  // Setup starts from its first page each time, and the desktop's menu with a
  // mouse of its own.
  if (scene.startsWith('setup,') || scene == 'an app\'s menu') {
    await settleSurface(tester);
    while (tester.takeException() != null) {}
  }
  await pumpSurface(tester, _scenes[scene]!, size, tokens);
  while (tester.takeException() != null) {}
  return _controls();
}

/// The control called [label] further down a list, or null. Taller rows leave
/// fewer of them on the screen.
Future<({Element element, Rect rect, double words})?> _scrolledTo(
  WidgetTester tester,
  String label,
) async {
  final lists = tester.stateList<ScrollableState>(find.byType(Scrollable));
  for (final list in lists.toList()) {
    final position = list.position;
    for (
      var at = 0.0;
      at <= position.maxScrollExtent;
      at += position.viewportDimension / 2
    ) {
      position.jumpTo(at);
      await tester.pump();
      if (_controls()[label] case final found?) return found;
    }
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    if (_controls()[label] case final found?) return found;
  }
  return null;
}

/// What is wrong with [scene] under [tokens], against Denial's own.
Future<List<String>> _faults(
  WidgetTester tester,
  String scene,
  Size size,
  ShellDesignTokens tokens,
) async {
  final own = _own[(scene, size)] ??= await _shown(
    tester,
    scene,
    size,
    ShellDesignTokens.denial,
  );
  expect(own, isNotEmpty, reason: scene);
  final now = await _shown(tester, scene, size, tokens);
  final window = (Offset.zero & size).inflate(0.5);
  final faults = <String>[];
  for (final MapEntry(key: label, value: (element: _, :rect, :words))
      in own.entries) {
    final at = now[label] ?? await _scrolledTo(tester, label);
    if (at == null) {
      faults.add('$label is gone');
      continue;
    }
    var place = at.rect;
    if (window.intersect(rect) == rect && window.intersect(place) != place) {
      // Of a list too long for the window, each can be brought into it.
      if (Scrollable.maybeOf(at.element) != null) {
        await Scrollable.ensureVisible(at.element, alignment: 0.5);
        await tester.pump();
        place = _at(at.element);
      }
      if (window.intersect(place) != place) {
        faults.add('$label at $place is outside');
      }
    }
    final floor = math.min(leastKey, rect.shortestSide) - 0.5;
    if (at.rect.shortestSide < floor) {
      faults.add('$label at ${at.rect} is under $floor');
    }
    if (at.words < math.min(_leastWords, words - 0.5)) {
      faults.add('$label has words ${at.words} tall');
    }
  }
  return faults;
}

void main() {
  final places = filePlaces;

  test('the file has the numbers this sets', () {
    expect(places.length, greaterThan(200));
    expect(
      places.map((at) => at.join('.')),
      containsAll([
        'lock.dot',
        'lock.messageHeight',
        'home.holdMenu.row',
        'shade.roundButtonSize',
        'space.touchUnit',
      ]),
    );
  });

  for (final (which, end) in ['least', 'most'].indexed) {
    for (final scene in _scenes.keys) {
      testWidgets('$scene with every number at its $end', (tester) async {
        final sections = fileSections(least: which == 0);
        final faults = <String>[];
        for (final size in _sizes) {
          for (final MapEntry(key: part, value: section) in sections.entries) {
            final tokens = fileTokens(section);
            if (section.isEmpty) continue;
            expect(tokens, isNotNull, reason: part);
            faults.addAll([
              for (final fault in await _faults(tester, scene, size, tokens!))
                '$part $end, ${size.width.toInt()} wide: $fault',
            ]);
          }
        }
        expect(faults, isEmpty);
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      });
    }
  }

  // One at a time too, where a layout shares its room out: a part that takes
  // it all hides behind another that takes it too.
  for (final (scene, part) in const [
    ('the PIN pad', 'lock.'),
    ('an app\'s PIN', 'lock.'),
    ('the hold menu', 'home.holdMenu.'),
  ]) {
    testWidgets('$scene with each of $part* at its ends', (tester) async {
      final faults = <String>[];
      for (final at in places) {
        final name = at.join('.');
        if (!name.startsWith(part)) continue;
        for (final value in fileEnds(at)) {
          for (final size in _sizes) {
            faults.addAll([
              for (final fault in await _faults(
                tester,
                scene,
                size,
                fileTokens(fileWith(at, value))!,
              ))
                '$name $value, ${size.width.toInt()} wide: $fault',
            ]);
          }
        }
      }
      expect(faults, isEmpty);
      await settleSurface(tester);
      while (tester.takeException() != null) {}
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

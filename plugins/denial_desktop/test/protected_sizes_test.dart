// Every number a theme file may hold, at the least and at the most that the
// shell accepts, on each surface that someone unlocks, types or confirms
// with, on a small phone and on a tall one: each control is still there,
// inside the window, no smaller than Denial draws it or than a finger needs,
// and its words are tall enough to read.
import 'dart:math' as math;

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/desk_scenes.dart';
import 'support/floating_scenes.dart';
import 'support/flow_scenes.dart';
import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

const _sizes = [Size(360, 640), Size(608, 1344)];

/// The least a word measures from top to bottom.
const _leastWords = 8.0;

class _Details implements DesktopAppDetailsReader {
  @override
  Future<DesktopAppDetails> load(DesktopApp app) async =>
      const DesktopAppDetails(
        installer: FlatpakInstaller('org.mozilla.firefox', systemWide: true),
      );
}

SurfaceScene _removable(SurfaceScene scene) => (
  name: scene.name,
  overrides: () => [
    ...scene.overrides(),
    desktopAppDetailsReaderProvider.overrideWithValue(_Details()),
  ],
  build: scene.build,
  then: scene.then,
);

SurfaceScene _named(List<({SurfaceScene scene, Size size})> scenes, String n) =>
    scenes.firstWhere((it) => it.scene.name == n).scene;

final _scenes = <String, SurfaceScene>{
  'the PIN pad': pinScene(),
  'the SIM pad': pinScene(sim: true),
  'the password': pinScene(password: true),
  'an app\'s PIN': verificationScene(pinLength: 6),
  'an app\'s password': verificationScene(),
  'setup': _named(flowScenes, 'setup'),
  'the hold menu': _removable(
    surfaceScenes.firstWhere((it) => it.name == 'home-hold'),
  ),
  'an app\'s menu': _removable(_named(deskScenes, 'app-menu-touch')),
  'the power menu': _named(deskScenes, 'power-menu'),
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

/// Those below a [ShellTrustedControls], and each row of a menu.
_Controls _controls() {
  final found = <String, ({Element element, Rect rect, double words})>{};
  final buttons = find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        (widget.properties.label ?? '').isNotEmpty,
  );
  for (final element in buttons.evaluate()) {
    var covered = false;
    element.visitAncestorElements((above) {
      covered =
          above.widget is ShellTrustedControls ||
          const {
            '_MenuRow',
            '_AppMenuRow',
          }.contains('${above.widget.runtimeType}');
      return !covered;
    });
    if (!covered) continue;
    var words = double.infinity;
    void read(Element inside) {
      final widget = inside.widget;
      if (widget is RichText || widget is ShellBuiltInIcon) {
        words = math.min(words, _at(inside).height);
      }
      if (widget is! ShellBuiltInIcon) inside.visitChildren(read);
    }

    element.visitChildren(read);
    found[(element.widget as Semantics).properties.label!] = (
      element: element,
      rect: _at(element),
      words: words,
    );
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
  await pumpSurface(tester, _scenes[scene]!, size, tokens);
  while (tester.takeException() != null) {}
  return _controls();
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
    final at = now[label];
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

/// The number at each place in [json], but colours and flags.
Iterable<List<String>> _numbers(Object? json, [List<String> at = const []]) =>
    switch (json) {
      final Map<String, Object?> map => [
        for (final MapEntry(:key, :value) in map.entries)
          ..._numbers(value, [...at, key]),
      ],
      // Null is a number, or a name, that Denial leaves unsaid.
      num() || null => [at],
      _ => const [],
    };

Map<String, Object?> _only(List<String> at, num value) => {
  at.first: at.length == 1 ? value : _only(at.sublist(1), value),
};

/// The theme of a file that says only [value] at [at], or null when the
/// shell refuses it.
ShellDesignTokens? _tokens(Map<String, Object?> section) {
  final unknown = <String>[];
  try {
    final tokens = ShellThemeFile.tokens(section, 'sizes', unknown);
    return unknown.isEmpty ? tokens : null;
  } on FormatException {
    return null;
  }
}

/// The least and the most of what a file may say at [at].
List<num> _ends(List<String> at) => [
  [
    0,
    0.01,
    0.3,
    1,
    24,
    100,
  ].firstWhere((value) => _tokens(_only(at, value)) != null, orElse: () => -1),
  [
    10000,
    1000,
    900,
    200,
    100,
    21,
    10,
    8,
    1,
    0.9,
  ].firstWhere((value) => _tokens(_only(at, value)) != null, orElse: () => -1),
].where((value) => value >= 0).toList();

void _put(Map<String, Object?> into, List<String> at, num value) {
  var map = into;
  for (final key in at.take(at.length - 1)) {
    map =
        map.putIfAbsent(key, () => <String, Object?>{})!
            as Map<String, Object?>;
  }
  map[at.last] = value;
}

void main() {
  final places = [
    for (final at in _numbers(
      ShellThemeFile.sectionOf(ShellDesignTokens.denial, complete: true),
    ))
      // Weights and times move nothing.
      if (!at.last.toLowerCase().contains('weight') && at.first != 'motion') at,
  ];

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
        // Each part of the file alone, and all of them together.
        final parts = {for (final at in places) at.first};
        final sections = <String, Map<String, Object?>>{
          'everything': {},
          for (final part in parts) part: {},
        };
        for (final at in places) {
          final ends = _ends(at);
          if (ends.isEmpty) continue;
          final value = which == 0 ? ends.first : ends.last;
          _put(sections['everything']!, at, value);
          _put(sections[at.first]!, at, value);
        }
        final faults = <String>[];
        for (final size in _sizes) {
          for (final MapEntry(key: part, value: section) in sections.entries) {
            final tokens = _tokens(section);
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
        for (final value in _ends(at)) {
          for (final size in _sizes) {
            faults.addAll([
              for (final fault in await _faults(
                tester,
                scene,
                size,
                _tokens(_only(at, value))!,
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

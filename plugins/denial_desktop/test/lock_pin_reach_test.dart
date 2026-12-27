// The way back into the phone under any theme file the shell accepts: a
// swipe up opens the PIN pad, and every key of it is on the screen, large
// enough, hit where it is drawn and readable, on a small phone and a large
// one, upright and turned, with large text too.
import 'dart:math';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pin_reach.dart';
import 'support/surface_scenes.dart';

Map<String, Object?> _at(List<String> path, Object? value) => {
  path.first: path.length == 1 ? value : _at(path.sublist(1), value),
};

ShellDesignTokens? _tokens(Map<String, Object?> section) {
  try {
    return ShellThemeFile.tokens(section, 'extreme', []);
  } on FormatException {
    return null;
  }
}

const _face = {
  'dateTop': 176,
  'dateGap': 11,
  'notesGap': 66,
  'margin': 44,
  'turnedNotesTop': 22,
};

/// Every number of the sections the lock draws from, with the least and
/// the most a file may give it.
final List<(List<String>, List<num>)> _numbers = () {
  final all = ShellThemeFile.sectionOf(
    const ShellDesignTokens(
      id: 'all',
      lock: ShellLockTokens(
        centredFace: ShellLockCentredFace(
          dateTop: 176,
          dateGap: 11,
          notesGap: 66,
          margin: 44,
          turnedNotesTop: 22,
        ),
      ),
    ),
    complete: true,
  );
  final found = <(List<String>, List<num>)>[];
  void visit(Object? json, List<String> path) {
    // A spring is taken as a pair, and never moves the pad.
    if (path.last == 'spring') return;
    if (json is Map<String, Object?>) {
      json.forEach((key, value) => visit(value, [...path, key]));
    } else if (json is num) {
      // An optional part's number needs the part's others beside it.
      Map<String, Object?> section(num value) => path.contains('centredFace')
          ? {
              'lock': {
                'centredFace': {..._face, path.last: value},
              },
            }
          : _at(path, value);
      final accepted = [
        for (final value in const [
          -100, 0, 0.000001, 0.01, 0.05, 0.1, 0.2, 0.25, 0.5, 1, 10, 21, //
          100, 200, 1000, 10000, 60000, 100000,
        ])
          if (_tokens(section(value)) != null) value,
      ];
      found.add((path, [accepted.reduce(min), accepted.reduce(max)]));
    }
  }

  for (final part in ['lock', 'notifications', 'type', 'space', 'motion']) {
    visit(all[part], [part]);
  }
  return found;
}();

/// [values], one per field, as one section.
Map<String, Object?> _all(num Function(List<String> path, List<num> ends) of) {
  final section = <String, Object?>{};
  for (final (path, ends) in _numbers) {
    var at = section;
    for (final key in path.take(path.length - 1)) {
      at =
          at.putIfAbsent(key, () => <String, Object?>{})!
              as Map<String, Object?>;
    }
    at[path.last] = of(path, ends);
  }
  return section;
}

/// The pad's faults under [tokens], with the exceptions its frames threw.
Future<List<String>> _faults(
  WidgetTester tester,
  Size size,
  ShellDesignTokens tokens, {
  double textScale = 1,
  bool sim = false,
  bool rejected = false,
  int notes = 0,
}) async {
  // The camera's side and the rounded foot, on every other run.
  final inset = !rejected
      ? EdgeInsets.zero
      : size.width < size.height
      ? const EdgeInsets.only(top: 32, bottom: 16)
      : const EdgeInsets.only(left: 32, bottom: 16);
  final thrown = <String>{};
  final before = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = '${details.exception}';
    // An app icon the test has no asset for; a line of a card or of the
    // clock wider than its box.
    if (text.contains('AssetManifest') || text.contains('overflowed')) return;
    thrown.add(text.split('\n').first);
  };
  try {
    await pumpSurface(
      tester,
      pinScene(sim: sim, rejected: rejected, notes: notes, inset: inset),
      size,
      tokens,
      textScale: textScale,
    );
    final icons = sim ? 2 : 1;
    // Four digits bring delete, and the SIM's confirm.
    for (final digit in digitKeys().take(4).toList()) {
      final at = rectOf(digit).center;
      if ((Offset.zero & size).contains(at)) await tester.tapAt(at);
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    return [...padFaults(tester, size, icons: icons, inset: inset), ...thrown];
  } finally {
    await settleSurface(tester);
    FlutterError.onError = before;
  }
}

void main() {
  pinSizes.forEach((side, size) {
    testWidgets('Denial\'s own, $side, text 1 to 3 times', (tester) async {
      for (final scale in [1.0, 2.0, 3.0]) {
        for (final sim in [false, true]) {
          expect(
            await _faults(
              tester,
              size,
              ShellDesignTokens.denial,
              textScale: scale,
              sim: sim,
              rejected: true,
              notes: 3,
            ),
            isEmpty,
            reason: 'text $scale, sim $sim',
          );
        }
      }
    });

    testWidgets('Denial\'s title and dots show beside the pad, $side', (
      tester,
    ) async {
      await pumpSurface(tester, pinScene(), size, ShellDesignTokens.denial);
      expect(
        rectOf(find.text('Enter PIN').evaluate().single).height,
        greaterThan(12),
      );
      expect(dotsHeight(), greaterThan(7));
      // The keys shrink before their rows close up.
      final keys = digitKeys();
      expect(
        rectOf(keys[4]).top - rectOf(keys[1]).bottom,
        greaterThan(rectOf(keys[1]).height * 0.15),
      );
      while (tester.takeException() != null) {}
      await settleSurface(tester);
    });

    testWidgets('each value at its ends, $side', (tester) async {
      final broken = <String>[];
      for (final (path, ends) in _numbers) {
        // The rest cannot reach the pad alone; the mixes below have them.
        if (path.first != 'lock') continue;
        for (final value in ends.toSet()) {
          final section = path.contains('centredFace')
              ? {
                  'lock': {
                    'centredFace': {..._face, path.last: value},
                  },
                }
              : _at(path, value);
          final faults = await _faults(tester, size, _tokens(section)!);
          if (faults.isNotEmpty) {
            broken.add('${path.join('.')} = $value: ${faults.take(3)}');
          }
        }
      }
      expect(broken, isEmpty, reason: broken.join('\n'));
    });

    testWidgets('values at their ends together, $side', (tester) async {
      final random = Random(7);
      final mixes = <String, Map<String, Object?>>{
        'all least': _all((path, ends) => ends.first),
        'all most': _all((path, ends) => ends.last),
        for (var i = 0; i < 30; i++)
          'mix $i': _all((path, ends) => ends[random.nextInt(2)]),
        for (var i = 0; i < 10; i++)
          'mild $i': _all(
            (path, ends) =>
                random.nextInt(8) == 0 ? ends[random.nextInt(2)] : _now(path),
          ),
      };
      final broken = <String>[];
      for (final MapEntry(key: name, value: section) in mixes.entries) {
        final tokens = _tokens(section);
        if (tokens == null) {
          broken.add('$name was refused');
          continue;
        }
        for (final (scale, sim) in [(1.0, false), (2.0, true)]) {
          final faults = await _faults(
            tester,
            size,
            tokens,
            textScale: scale,
            sim: sim,
            rejected: true,
            notes: 6,
          );
          if (faults.isNotEmpty) {
            broken.add('$name, text $scale, sim $sim: ${faults.take(4)}');
          }
        }
      }
      expect(broken, isEmpty, reason: broken.join('\n'));
    });
  });

  testWidgets('a digit stands out from its key, whatever the fills', (
    tester,
  ) async {
    for (final section in [
      {'keyRest': 1, 'keyRestDisabled': 1},
      {'keyRest': 1, 'stageScrim': 1},
      {'digitWeight': 1, 'lettersInk': 0},
    ]) {
      await pumpSurface(
        tester,
        pinScene(),
        surfacePortrait,
        // Opaque tiers draw plain keys, which the theme fills; glass has none.
        _tokens({
          'lock': section,
          'states': {'opaqueTiers': true},
        })!,
      );
      final rect = rectOf(digitKeys()[8]);
      final board = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(surfaceBoard),
      );
      final contrast = await tester.runAsync(() async {
        final image = await board.toImage();
        final bytes = (await image.toByteData())!;
        var least = 1.0, most = 0.0;
        for (var y = rect.top.ceil() + 12; y < rect.bottom - 12; y++) {
          for (var x = rect.left.ceil() + 24; x < rect.right - 24; x++) {
            final at = (y * image.width + x) * 4;
            final light = Color.fromARGB(
              255,
              bytes.getUint8(at),
              bytes.getUint8(at + 1),
              bytes.getUint8(at + 2),
            ).computeLuminance();
            least = min(least, light);
            most = max(most, light);
          }
        }
        return (most + 0.05) / (least + 0.05);
      });
      expect(contrast, greaterThan(4.5), reason: '$section');
      while (tester.takeException() != null) {}
      await settleSurface(tester);
    }
  });

  testWidgets('light digits keep their scrim over a bright wallpaper', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      pinScene(),
      surfacePortrait,
      _tokens({
        'lock': {'stageScrim': 0},
      })!,
    );
    final scrim = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .firstWhere(
          (painter) => '${painter.runtimeType}' == '_PinStageScrimPainter',
        );
    expect(
      ((scrim as dynamic).color as Color).a,
      closeTo(ShellLockTokens.denial.stageScrim, 0.01),
    );
    while (tester.takeException() != null) {}
    await settleSurface(tester);
  });
}

final Map<String, Object?> _denial = ShellThemeFile.sectionOf(
  ShellDesignTokens.denial,
  complete: true,
);

/// Denial's number at [path], or the sample face's.
num _now(List<String> path) {
  if (path.contains('centredFace')) return _face[path.last]!;
  Object? at = _denial;
  for (final key in path) {
    at = (at! as Map<String, Object?>)[key];
  }
  return at! as num;
}

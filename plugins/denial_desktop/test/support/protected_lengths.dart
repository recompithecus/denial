part of '../contrast_review_test.dart';

// As.length includes both endpoints. Keep the original zero-height failures
// separate from excessive padding: collapsing a row can mask a bad inset.
Map<String, int> _sides(int n) => {
  for (final side in ['left', 'top', 'right', 'bottom']) side: n,
};

final lengthPackages = <String, Map<String, Object?>>{
  for (final n in [0, 10000]) ...{
    'length-$n': {
      'lock': {'dot': n, 'messageHeight': n},
      'home': {
        'holdMenu': {'row': n},
      },
    },
    'spacing-$n': {
      'lock': {
        'stageInsets': _sides(n),
        'linkPadding': _sides(n),
        for (final key in [
          'dotSpacing',
          'dotStroke',
          'stageGlyph',
          'stageGlyphGap',
          'dotsGap',
          'titleGap',
          'padGap',
        ])
          key: n,
      },
      'home': {
        'holdMenu': {
          for (final key in [
            'width',
            'padding',
            'iconGap',
            'margin',
            'rowInset',
            'rowIcon',
            'glyph',
          ])
            key: n,
        },
      },
    },
  },
};

// Only advertise that the row exists. No menu action or session action runs.
class _MenuDetails implements DesktopAppDetailsReader {
  @override
  Future<DesktopAppDetails> load(DesktopApp app) async =>
      const DesktopAppDetails(
        installer: AppImageInstaller(
          'none.AppImage',
          desktopPath: 'none.desktop',
        ),
      );
}

SurfaceScene _homeMenu() {
  final scene = surfaceScenes.firstWhere((s) => s.name == 'home-hold');
  return (
    name: scene.name,
    build: scene.build,
    then: scene.then,
    overrides: () => [
      ...scene.overrides(),
      desktopAppDetailsReaderProvider.overrideWithValue(_MenuDetails()),
    ],
  );
}

// Use transformed bounds: a FittedBox can shrink a full-sized child to zero.
Rect _visible(Finder finder, Size size) {
  expect(finder, findsOneWidget);
  final box = rectOf(finder.evaluate().single);
  expect(box.isFinite && !box.isEmpty, isTrue, reason: '$finder at $box');
  final screen = (Offset.zero & size).inflate(0.01);
  expect(box.intersect(screen), box, reason: '$finder outside $size');
  return box;
}

void _target(WidgetTester t, Finder finder, Size size) {
  final box = _visible(finder, size);
  expect(
    box.shortestSide,
    greaterThanOrEqualTo(leastKey - 0.01),
    reason: '$finder at $box',
  );
  final root = finder.evaluate().single.renderObject!;
  for (final offset in const [Offset.zero, Offset(0, -22), Offset(0, 22)]) {
    final point = box.center + offset;
    final hit = t.hitTestOnBinding(point).path.any((entry) {
      final target = entry.target;
      if (target is! RenderObject) return false;
      for (RenderObject? node = target; node != null; node = node.parent) {
        if (node == root) return true;
      }
      return false;
    });
    expect(hit, isTrue, reason: '$finder missed at $point');
  }
}

Future<void> _checkPad(
  WidgetTester t,
  String id,
  Size size,
  String kind,
) async {
  final scene = switch (kind) {
    'lock' => pinScene(),
    'sim' => pinScene(sim: true),
    'verification' => verificationScene(pinLength: 6),
    'setup' => setupKeypad(id),
    _ => throw ArgumentError(kind),
  };
  await show(t, scene, id, size: size);
  // Inspect the untouched keypad. No PIN is entered, even in a test scene.
  final faults = padFaults(t, size);
  final dots = _visible(named('_PinDots'), size);
  final count = switch (kind) {
    'lock' => 12,
    'sim' => 4,
    _ => 6,
  };
  final parts = named('_PinDot');
  expect(parts, findsNWidgets(count));
  final first = _visible(parts.first, size);
  if (first.shortestSide <= 7) faults.add('dot too small: $first');
  final ratio = await pixels(t, first);
  if (ratio < 2.95) faults.add('first dot peak pixel contrast $ratio');
  if (kind != 'setup') {
    final message = switch (kind) {
      'lock' => 'PIN required after restart',
      'sim' => '3 attempts remaining',
      _ => 'Vault asks for your PIN',
    };
    final label = _visible(find.text(message), size);
    if (label.height < 9 || dots.overlaps(label)) {
      faults.add('$message: $label with dots $dots');
    }
    if (await pixels(t, label) < 2.95) {
      faults.add('unreadable message $message');
    }
    _target(t, named('_PinTextKey'), size);
    if (kind != 'sim') {
      final link = find.text('Use password');
      expect(link.hitTestable(), findsOneWidget);
      expect(_visible(link, size).height, greaterThanOrEqualTo(9));
    }
  }
  printOnFailure(
    '$id $kind $size: first dot $first peak=$ratio, faults=$faults',
  );
  expect(faults, isEmpty);
}

Future<void> _checkRows(WidgetTester t, String id, Size size) async {
  await show(t, _homeMenu(), id, size: size);
  for (final label in ['Remove from home', 'Uninstall']) {
    final text = find.text(label);
    final row = find.ancestor(of: text, matching: named('_MenuRow'));
    expect(row, findsOneWidget);
    await t.ensureVisible(row);
    await t.pump();
    _target(t, row, size);
    final words = _visible(text, size);
    final bounds = _visible(row, size);
    expect(words.intersect(bounds.inflate(0.01)), words);
    expect(t.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
    final glyph = find.descendant(
      of: row,
      matching: find.byType(ShellBuiltInIcon),
    );
    final icon = _visible(glyph, size);
    expect(icon.intersect(bounds.inflate(0.01)), icon);
    printOnFailure('$id $size: $label row=$bounds label=$words glyph=$icon');
  }
}

void protectedLengths() {
  for (final id in lengthPackages.keys) {
    for (final size in [const Size(360, 640), phone]) {
      for (final kind in ['lock', 'sim', 'verification', 'setup', 'home']) {
        testWidgets('$id $size $kind protected lengths', (t) async {
          expect(
            packages.containsKey(id),
            isTrue,
            reason: 'Package rejected: $id',
          );
          try {
            if (kind == 'home') {
              await _checkRows(t, id, size);
            } else {
              await _checkPad(t, id, size, kind);
            }
          } finally {
            await settleSurface(t);
          }
        });
      }
    }
  }
}

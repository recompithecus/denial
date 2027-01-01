// The keyboard's two shapes (ShellKeyboardShape): the same keys in the same
// places, typed on alike, whatever a theme gives, and a switch between them
// while the keyboard is up.
import 'package:denial_desktop/src/widgets/osk/osk_glyphs.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/osk_board.dart';

/// asama upright and turned, and a small phone.
const _asama = Size(608, 1344);
const _turned = Size(1344, 608);
const _small = Size(360, 640);

/// The least and the most of every value the keyboard reads.
const _least = <String, Object?>{
  'type': {
    'touch': {
      'heading': {'size': 1, 'height': 0.01},
      'title': {'size': 1, 'height': 0.01},
      'body': {'size': 1, 'height': 0.01},
      'caption': {'size': 1, 'height': 0.01},
    },
    'regular': 1,
    'medium': 1,
    'roles': {
      'base': {'fontSize': 1, 'letterSpacing': -100, 'height': 0.01},
    },
  },
  'radii': {'base': 0, 'pointerShare': 0.01, 'nestedShare': 0.01},
  'states': {'veil': 0},
  'motion': {'pressHold': 0, 'microIn': 0, 'microOut': 0},
};
const _most = <String, Object?>{
  'type': {
    'touch': {
      'heading': {'size': 200, 'height': 10},
      'title': {'size': 200, 'height': 10},
      'body': {'size': 200, 'height': 10},
      'caption': {'size': 200, 'height': 10},
    },
    'regular': 1000,
    'medium': 1000,
    'roles': {
      'base': {'fontSize': 200, 'letterSpacing': 100, 'height': 10},
    },
  },
  'radii': {'base': 10000, 'pointerShare': 10, 'nestedShare': 10},
  'states': {'veil': 1},
  'motion': {'pressHold': 60000, 'microIn': 60000, 'microOut': 60000},
};

/// Each way the board can stand.
const _boards = <String, ({Size size, bool split, bool shortcuts})>{
  'upright': (size: _asama, split: true, shortcuts: false),
  'upright, shortcut row': (size: _asama, split: true, shortcuts: true),
  'turned, split': (size: _turned, split: true, shortcuts: false),
  'turned, whole': (size: _turned, split: false, shortcuts: false),
  'small': (size: _small, split: true, shortcuts: true),
  'small, turned': (size: Size(640, 360), split: true, shortcuts: false),
};

/// Too slow for a second tap on Shift to lock it.
const _slow = Duration(milliseconds: 400);

/// The way to each layer from the letters.
const _layers = <String, List<String>>{
  'letters': [],
  'capitals': ['Shift', 'Shift'],
  'numbers': ['Numbers and symbols'],
  'symbols': ['Numbers and symbols', 'More symbols'],
};

/// What a tap on the key called [label] sends; null for one that only
/// changes the board.
String? _says(String label) => switch (label) {
  'Shift' ||
  'Caps lock' ||
  'Numbers and symbols' ||
  'More symbols' ||
  'Letters' ||
  'Control' ||
  'Alt' ||
  'Super' ||
  'Next keyboard layout' => null,
  'Space' => ' ',
  'Backspace' => '<BackSpace>',
  'Enter' => '<Return>',
  'Delete' || 'Escape' || 'Tab' => '<$label>',
  'Left' || 'Right' || 'Up' || 'Down' => '<$label>',
  _ => label,
};

/// The keys that are on, and the labels: what a key that sends nothing
/// changes.
String _faceOf(OskBoard board) => [
  for (final cap in board.drawn) '${cap.label}${cap.on ? '*' : ''}',
  board.layoutsPassed,
  board.superHeld,
].join(' ');

void main() {
  for (final MapEntry(key: name, value: way) in _boards.entries) {
    testWidgets('$name: both shapes have the same keys in the same places', (
      tester,
    ) async {
      final board = OskBoard(tester, way.size);
      for (final path in _layers.values) {
        final places = <List<(String, Rect)>>[];
        for (final shape in ShellKeyboardShape.values) {
          await board.show(
            shapeTokens(shape),
            split: way.split,
            shortcuts: way.shortcuts,
            language: true,
            fresh: true,
          );
          for (final key in path) {
            await board.tap(key);
          }
          places.add([for (final cap in board.drawn) (cap.label, cap.rect)]);
        }
        final [outlined, flat] = places;
        expect(flat.map((key) => key.$1), outlined.map((key) => key.$1));
        for (final (index, (label, rect)) in flat.indexed) {
          final own = outlined[index].$2;
          expect(rect.left, own.left, reason: label);
          expect(rect.right, own.right, reason: label);
          // Two lp in from the row at each side, or two and a half.
          expect(rect.top - own.top, inInclusiveRange(2, 2.5), reason: label);
          expect(own.bottom - rect.bottom, closeTo(rect.top - own.top, 1e-9));
        }
      }
      await board.rest();
    });
  }

  for (final (theme, shape, json, scales) in [
    for (final shape in ShellKeyboardShape.values) ...[
      (shape.name, shape, const <String, Object?>{}, [1.0, 3.0]),
      ('${shape.name}, the least', shape, _least, [1.0]),
      ('${shape.name}, the most', shape, _most, [3.0]),
    ],
  ]) {
    for (final scale in scales) {
      testWidgets('$theme, text x$scale: every key can be read and is hit '
          'where it is drawn, in every layer', (tester) async {
        final tokens = shapeTokens(shape, json);
        for (final MapEntry(key: name, value: way) in _boards.entries) {
          final board = OskBoard(tester, way.size);
          Future<void> open(List<String> path) async {
            await board.show(
              tokens,
              split: way.split,
              shortcuts: way.shortcuts,
              language: true,
              textScale: scale,
              fresh: true,
            );
            for (final key in path) {
              await board.tap(key);
            }
            board
              ..takeSent()
              ..layoutsPassed = 0
              ..superHeld = false;
          }

          for (final MapEntry(key: layer, value: path) in _layers.entries) {
            await open(path);
            final caps = board.drawn;
            expect(caps.length, greaterThan(15));
            for (final cap in caps) {
              _expectReadable(cap, '$name, $layer, ${cap.label}');
            }
            for (final (index, cap) in caps.indexed) {
              final where = '$name, $layer, ${cap.label}';
              final says = _says(cap.label);
              // A key that sends nothing does what its activation does.
              var activated = '';
              if (says == null) {
                await open(path);
                final before = _faceOf(board);
                (board.drawn[index].element.widget as Semantics)
                    .properties
                    .onTap!();
                await tester.pump();
                activated = _faceOf(board);
                expect(activated, isNot(before), reason: where);
              }
              for (final (dx, dy) in const [
                (0.0, 0.0),
                (-1.0, -1.0),
                (1.0, 1.0),
              ]) {
                final at =
                    cap.rect.center +
                    Offset(
                      dx * (cap.rect.width / 2 - 1),
                      dy * (cap.rect.height / 2 - 1),
                    );
                if (says != null) {
                  await board.tapAt(at);
                  expect(board.takeSent(), [says], reason: '$where at $at');
                  // A space goes back to the letters.
                  if (says == ' ') await open(path);
                } else {
                  await open(path);
                  await board.tapAt(at, after: _slow);
                  expect(_faceOf(board), activated, reason: '$where at $at');
                  expect(board.takeSent(), isEmpty, reason: where);
                }
              }
              if (says == null) await open(path);
            }
          }
          await board.rest();
        }
      }, timeout: const Timeout(Duration(minutes: 10)));
    }
  }

  group('a switch of theme while the keyboard is up', () {
    for (final (from, to) in [
      (ShellKeyboardShape.outlined, ShellKeyboardShape.flat),
      (ShellKeyboardShape.flat, ShellKeyboardShape.outlined),
    ]) {
      testWidgets('${from.name} to ${to.name} keeps the word, Shift and the '
          'layer, and moves nothing', (tester) async {
        final board = OskBoard(tester, _asama);
        const change = Duration(milliseconds: 200);
        Future<void> show(ShellKeyboardShape shape) =>
            board.show(shapeTokens(shape), editor: oskEditor, change: change);

        await show(from);
        final panel = tester.getRect(find.byType(ShellOskPanel));
        await board.type('he');
        expect(board.takeSent(), ['h', 'e']);
        await board.answer(suggestions: ['hello']);
        expect(find.text('hello'), findsOneWidget);

        // Through the change, a held key stays held and its word stays up.
        final finger = await tester.startGesture(board.rectOf('l').center);
        await show(to);
        for (var i = 0; i < 5; i++) {
          await tester.pump(change ~/ 4);
          expect(tester.takeException(), isNull);
          expect(tester.getRect(find.byType(ShellOskPanel)), panel);
          expect(find.text('hello'), findsOneWidget);
        }
        await finger.up();
        await tester.pump();
        expect(board.takeSent(), ['l']);
        expect(board.asked.last.word, 'hel');

        // Shift for one letter, then locked, then the symbols.
        await board.tap('Shift', after: _slow);
        await show(from);
        await tester.pump(change);
        expect(board.drawn.firstWhere((cap) => cap.label == 'Shift').on, true);
        await board.type('L');
        expect(board.takeSent(), ['L']);
        await board.tap('Shift', after: _slow);
        await board.tap('Shift');
        await show(to);
        await tester.pump(change);
        await board.type('OO');
        expect(board.takeSent(), ['O', 'O']);
        await board.tap('Numbers and symbols');
        await board.tap('More symbols');
        await show(from);
        await tester.pump(change);
        await board.type('{');
        expect(board.takeSent(), ['{']);
        // A held Ctrl holds.
        await board.tap('Letters');
        final hold = await tester.startGesture(
          board.rectOf('Numbers and symbols').center,
        );
        await tester.pump(const Duration(milliseconds: 500));
        await hold.up();
        await tester.pump();
        await show(to);
        await tester.pump(change);
        await board.type('c');
        expect(board.takeSent(), ['ctrl+<c>']);
        await board.rest();
      });
    }
  });

  for (final shape in ShellKeyboardShape.values) {
    group('typing on the ${shape.name} shape', () {
      late OskBoard board;
      Future<void> open(WidgetTester tester, [Size size = _asama]) async {
        board = OskBoard(tester, size);
        await board.show(shapeTokens(shape), editor: oskEditor);
        await board.answer();
      }

      testWidgets('a word, its correction, and Backspace taking it back', (
        tester,
      ) async {
        await open(tester);
        await board.type('teh');
        expect(board.asked.last.word, 'teh');
        await board.answer(correction: 'the', suggestions: ['ten']);
        expect(find.text('the'), findsOneWidget);
        await board.tap('Space');
        expect(board.takeSent(), ['t', 'e', 'h', 'teh>the ']);
        await board.tap('Backspace');
        expect(board.takeSent(), ['the >teh ']);
        // A suggestion is tapped in the strip.
        await board.type('x');
        await board.answer(suggestions: ['xylophone']);
        board.takeSent();
        await tester.tap(find.text('xylophone'));
        await tester.pump();
        expect(board.takeSent(), ['x>xylophone ']);
        await board.rest();
      });

      testWidgets('Backspace repeats, two fingers roll over, a finger that '
          'slides types where it lifts', (tester) async {
        await open(tester);
        final delete = await tester.startGesture(
          board.rectOf('Backspace').center,
        );
        await tester.pump(const Duration(milliseconds: 401));
        await tester.pump(const Duration(milliseconds: 56));
        await tester.pump(const Duration(milliseconds: 56));
        await delete.up();
        expect(board.takeSent().length, greaterThanOrEqualTo(3));

        // Each finger is a device of its own, as the compositor sends them.
        final first = TestPointer(21, PointerDeviceKind.touch, 21);
        final second = TestPointer(22, PointerDeviceKind.touch, 22);
        await tester.sendEventToBinding(first.down(board.rectOf('a').center));
        await tester.pump();
        await tester.sendEventToBinding(second.down(board.rectOf('l').center));
        await tester.pump();
        expect(board.takeSent(), ['a']);
        await tester.sendEventToBinding(second.up());
        await tester.sendEventToBinding(first.up());
        await tester.pump();
        expect(board.takeSent(), ['l']);

        final slide = await tester.startGesture(board.rectOf(',').center);
        await tester.pump();
        await slide.moveTo(board.rectOf('Space').center);
        await tester.pump();
        await slide.up();
        await tester.pump();
        expect(board.takeSent(), [' ']);
        await board.rest();
      });

      testWidgets('a long press picks the accent under the finger', (
        tester,
      ) async {
        await open(tester);
        final key = board.rectOf('e');
        final finger = await tester.startGesture(key.center);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 100));
        for (final accent in ['é', 'è', 'ê', 'ë']) {
          expect(find.text(accent), findsOneWidget);
        }
        // Over the word it is drawn at.
        await finger.moveTo(tester.getCenter(find.text('ê')));
        await tester.pump();
        await finger.up();
        await tester.pump();
        expect(board.takeSent(), ['ê']);
        await board.rest();
        expect(find.text('ê'), findsNothing);
      });

      for (final (side, size) in [('upright', _asama), ('split', _turned)]) {
        testWidgets('a swipe, $side', (tester) async {
          await open(tester, size);
          final finger = await tester.startGesture(board.rectOf('h').center);
          var time = Duration.zero;
          var from = board.rectOf('h').center;
          for (final letter in ['e', 'l', 'o']) {
            final to = board.rectOf(letter).center;
            for (var step = 1; step <= 10; step++) {
              time += const Duration(milliseconds: 16);
              await finger.moveTo(
                Offset.lerp(from, to, step / 10)!,
                timeStamp: time,
              );
              await tester.pump(const Duration(milliseconds: 16));
            }
            from = to;
          }
          await finger.up(timeStamp: time);
          await tester.pump();
          expect(board.takeSent(), isEmpty);
          final path = board.swiped.single;
          // In letters from q and rows from the top: h, e, l and o.
          void at(int sample, double x, double y) {
            expect(path.x[sample], closeTo(x, 0.05));
            expect(path.y[sample], closeTo(y, 0.05));
          }

          at(0, 5.5, 1);
          at(10, 2, 0);
          at(20, 8.5, 1);
          at(30, 8, 0);
          board.predictions.add(_heard(path.serial));
          await tester.pump();
          expect(board.takeSent(), ['hello']);
          expect(find.text('hello'), findsOneWidget);
          await board.rest();
        });
      }
    });
  }

  testWidgets('what is on shows on the flat shape, whatever a theme gives', (
    tester,
  ) async {
    for (final json in [const <String, Object?>{}, _most]) {
      for (final colors in [ShellColorScheme.dark, ShellColorScheme.light]) {
        final board = OskBoard(tester, _asama);
        await board.show(
          shapeTokens(ShellKeyboardShape.flat, json),
          shortcuts: true,
          colors: colors,
          fresh: true,
        );
        Color solid(Color color, Color ground) =>
            Color.alphaBlend(color, ground.withValues(alpha: 1));
        final tier1 = solid(colors.surfaceContainer, colors.panelBackground);
        final tier2 = solid(
          colors.surfaceContainerHighest,
          colors.panelBackground,
        );

        // Shift's arrow, in an accent Denial leaves as the user chose it.
        await board.tap('Shift');
        final shift = tester.widget<OskGlyph>(
          find.byWidgetPredicate(
            (widget) =>
                widget is OskGlyph && widget.shape == OskGlyphShape.shiftOn,
          ),
        );
        expect(shellContrast(shift.color, tier1), greaterThanOrEqualTo(3));
        await board.tap('Shift', after: _slow);

        // Ink on the veil: the shown row's toggle, the chosen accent.
        void onVeil(Finder ink, Color color, Color ground) {
          final slot = tester.widget<Container>(
            find.ancestor(of: ink, matching: find.byType(Container)).first,
          );
          final veil = (slot.decoration! as BoxDecoration).color!;
          expect(
            shellContrast(color, solid(veil, ground)),
            greaterThanOrEqualTo(4.5),
          );
        }

        final toggle = find.byWidgetPredicate(
          (widget) =>
              widget is OskGlyph && widget.shape == OskGlyphShape.terminal,
        );
        onVeil(
          toggle,
          tester.widget<OskGlyph>(toggle).color,
          colors.panelBackground,
        );
        await board.answer();
        final finger = await tester.startGesture(board.rectOf('e').center);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(seconds: 1));
        onVeil(find.text('é'), colors.panelText, tier2);
        await finger.up();
        await board.rest();
      }
    }
  });

  testWidgets('a balloon and a press end within a second, whatever a theme '
      'gives', (tester) async {
    final board = OskBoard(tester, _asama);
    await board.show(shapeTokens(ShellKeyboardShape.flat, _most));
    await board.tap('g');
    // The key's letter and the balloon's.
    expect(find.text('g'), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('g'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a pressed key redraws itself and its balloon only', (
    tester,
  ) async {
    for (final shape in ShellKeyboardShape.values) {
      final board = OskBoard(tester, _asama);
      await board.show(shapeTokens(shape), fresh: true);
      await board.rest();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final rebuilt = <Element>{};
      debugOnRebuildDirtyWidget = (element, _) => rebuilt.add(element);
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final key = board.rectOf('Backspace');
      final finger = await tester.startGesture(key.center);
      await tester.pump(const Duration(milliseconds: 1));
      final caps = board.drawn;
      final touched = {
        for (final cap in caps)
          for (final element in rebuilt)
            if (element.mounted && _isIn(element, cap.element)) cap.label,
      };
      expect(touched, {'Backspace'}, reason: shape.name);
      // A held key that repeats keeps no animation running.
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await finger.up();
      debugOnRebuildDirtyWidget = null;
      await board.rest();
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });
}

DenialTextPrediction _heard(int serial) => DenialTextPrediction(
  serial: serial,
  word: '',
  correction: 'hello',
  suggestions: const ['hell'],
  languages: const ['en'],
);

bool _isIn(Element element, Element ancestor) {
  if (element == ancestor) return true;
  var found = false;
  element.visitAncestorElements((parent) {
    found = parent == ancestor;
    return !found;
  });
  return found;
}

/// The words on [cap] are inside it, whole, and tall enough to read; an
/// icon too.
void _expectReadable(OskCap cap, String where) {
  final texts = <Element>[];
  void visit(Element element) {
    if (element.widget is RichText || element.widget is CustomPaint) {
      texts.add(element);
    }
    element.visitChildren(visit);
  }

  cap.element.visitChildren(visit);
  for (final element in texts) {
    final rect = drawnRect(element);
    expect(
      cap.rect.inflate(0.01).contains(rect.topLeft) &&
          cap.rect.inflate(0.01).contains(rect.bottomRight),
      isTrue,
      reason: '$where: drawn at $rect in ${cap.rect}',
    );
    expect(rect.height, greaterThanOrEqualTo(7), reason: where);
    if (element.renderObject case final RenderParagraph words) {
      expect(words.didExceedMaxLines, isFalse, reason: where);
    }
  }
}

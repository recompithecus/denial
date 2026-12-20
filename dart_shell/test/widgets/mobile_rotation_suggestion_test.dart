// The rotate button's contract with deniald and the lock: where it goes for
// each way the phone and the screen are turned, how long it stays, that a
// tap asks Denial to hold the offered way, and that it never shows while the
// session is locked.
import 'dart:math' as math;

import 'package:denial_desktop/src/widgets/mobile_rotation_suggestion.dart';
import 'package:denial_desktop/src/widgets/rotation_suggestion/rotation_suggestion_place.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// The phone's panel at its scale: 1216 x 2688 px at 2.25.
const _portrait = Size(540, 1195);
const _landscape = Size(1195, 540);
const _disc = 50.0;
const _edge = 44.0;
const _button = ValueKey('rotation-suggestion');

// Denial's default theme: motion.quick 160 ms, motion.pressHold 90 ms.
const _quick = Duration(milliseconds: 160);
const _press = Duration(milliseconds: 90);
const _shown = Duration(seconds: 5);

SuggestionPlace _place(int held, int offered, Size layout, {double kb = 0}) =>
    placeInLayout(
      held: held,
      offered: offered,
      layout: layout,
      disc: _disc,
      edge: _edge,
      keyboard: kb,
    );

class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final holds = <int>[];
  RotationSuggestion suggestion = RotationSuggestion.none;
  bool covered = false;
  Object? app = 1;
  double keyboard = 0;
  bool reduced = false;

  Future<void> pump() => tester.pumpWidget(
    DenialLocalizationScope(
      locale: const Locale('en'),
      child: MediaQuery(
        data: MediaQueryData(size: _portrait, disableAnimations: reduced),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RotationSuggestionOverlay(
                suggestion: suggestion,
                covered: covered,
                app: app,
                keyboard: keyboard,
                onHold: holds.add,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> offer(int? offered, {int held = 0}) {
    suggestion = RotationSuggestion(held: held, offered: offered);
    return pump();
  }

  /// Lets an animation that started in the last frame run its quick time.
  Future<void> settle() async {
    await tester.pump();
    await tester.pump(_quick);
  }

  bool get shown => find.byKey(_button).evaluate().isNotEmpty;

  double get opacity => tester
      .widget<Opacity>(
        find.descendant(
          of: find.byKey(_button),
          matching: find.byType(Opacity),
        ),
      )
      .opacity;

  Offset get center => tester.getCenter(find.byKey(_button));
}

Future<_Harness> _harness(WidgetTester tester) async {
  tester.view
    ..physicalSize = _portrait
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = _Harness(tester);
  await harness.pump();
  return harness;
}

void main() {
  group('placement, as the mock-up places it', () {
    test('portrait screen, phone turned right: the top right of the panel', () {
      final spot = _place(0, 1, _portrait);
      expect(spot.center, const Offset(540 - 44 - 25, 44 + 25));
      expect(spot.turn, closeTo(-math.pi / 2, 1e-9));
      expect(spot.landscape, isTrue);
      // The screen turns anticlockwise to meet the phone.
      expect(spot.sign, -1);
    });

    test('portrait screen, phone turned left: the bottom left', () {
      final spot = _place(0, 3, _portrait);
      expect(spot.center, const Offset(44 + 25, 1195 - 44 - 25));
      expect(spot.turn, closeTo(math.pi / 2, 1e-9));
      expect(spot.sign, 1);
    });

    test('portrait screen, phone upside down: the top left, a half turn', () {
      final spot = _place(0, 2, _portrait);
      expect(spot.center, const Offset(44 + 25, 44 + 25));
      expect(spot.turn.abs(), closeTo(math.pi, 1e-9));
      expect(spot.landscape, isFalse);
    });

    test(
      'landscape screen, phone held upright: the holder\'s bottom right',
      () {
        // Held at transform 270 (a quarter clockwise in the panel): the
        // panel's bottom right is the layout's top right.
        final spot = _place(3, 0, _landscape);
        expect(spot.center, const Offset(1195 - 44 - 25, 44 + 25));
        expect(spot.turn, closeTo(-math.pi / 2, 1e-9));
        // Held at transform 90: the layout's bottom left.
        final other = _place(1, 0, _landscape);
        expect(other.center, const Offset(44 + 25, 540 - 44 - 25));
        expect(other.turn, closeTo(math.pi / 2, 1e-9));
      },
    );

    test('an open keyboard under the corner puts the button just above it', () {
      final open = _place(1, 0, _landscape, kb: 200);
      expect(open.center, const Offset(44 + 25, 540 - 44 - 25 - 200));
      // A corner away from the keys stays.
      expect(
        _place(0, 1, _portrait, kb: 300).center,
        _place(0, 1, _portrait).center,
      );
    });
  });

  testWidgets('appears in quick time and leaves after five seconds', (
    tester,
  ) async {
    final h = await _harness(tester);
    expect(h.shown, isFalse);
    await h.offer(1);
    expect(h.shown, isTrue);
    expect(h.opacity, lessThan(0.5));
    await h.settle();
    expect(h.opacity, 1);
    expect(h.center, const Offset(471, 69));
    await tester.pump(_shown - _quick - const Duration(milliseconds: 1));
    expect(h.opacity, 1);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    await tester.pump(_quick ~/ 2);
    expect(h.opacity, closeTo(0.5, 0.05));
    await h.settle();
    await tester.pump();
    expect(h.shown, isFalse);
    expect(h.holds, isEmpty);
  });

  testWidgets('turning the phone back fades it out', (tester) async {
    final h = await _harness(tester);
    await h.offer(3);
    await h.settle();
    await h.offer(null);
    expect(h.shown, isTrue);
    await h.settle();
    expect(h.opacity, lessThan(0.05));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(h.shown, isFalse);
  });

  testWidgets('a tap holds the offered way after the press shows', (
    tester,
  ) async {
    final h = await _harness(tester);
    await h.offer(1);
    await h.settle();
    await tester.tap(find.byKey(_button));
    // The press is timed from the finger down in real time, so only its
    // first half is certain here.
    await tester.pump(_press ~/ 2);
    expect(h.holds, isEmpty);
    await tester.pump(_press ~/ 2);
    expect(h.holds, [1]);
    // Denial turns the screen and offers nothing more: the turn's snapshot
    // carries the pressed button away, so it goes at once.
    await h.offer(null, held: 1);
    expect(h.shown, isFalse);
  });

  testWidgets('never shows on the lock screen, whatever lockScreen.portrait '
      'says', (tester) async {
    final h = await _harness(tester);
    // Locked and held turned: the lock screen gets no button, though it is
    // below the button's layer.
    h.covered = true;
    await h.offer(1);
    await tester.pump(_shown);
    expect(h.shown, isFalse);
    // Unlocked while still held turned: it shows at once.
    h.covered = false;
    await h.pump();
    expect(h.shown, isTrue);
    await h.settle();
    // Locking takes it away at once.
    h.covered = true;
    await h.pump();
    expect(h.shown, isFalse);
    expect(find.byType(Opacity), findsNothing);
    await tester.pump(_shown);
    expect(h.holds, isEmpty);
  });

  testWidgets('another app takes the offer away', (tester) async {
    final h = await _harness(tester);
    await h.offer(1);
    await h.settle();
    h.app = 2;
    await h.pump();
    expect(h.shown, isFalse);
  });

  testWidgets('reduced motion: it appears and leaves at once', (tester) async {
    final h = await _harness(tester);
    h.reduced = true;
    await h.offer(1);
    expect(h.opacity, 1);
    await h.offer(null);
    expect(h.shown, isFalse);
  });
}

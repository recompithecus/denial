// The swipe up on the lock as a phone delivers it: touches stamped in the
// screen's own clock, some late, some frames long, the panel at 60 to 960 Hz,
// at rest and while the screen lights up again. Denial's Flutter makes a new
// path of them, one point a frame. Each swipe here takes 0.15 seconds or more,
// and opens the PIN pad, over no, few and many notifications.
//
// SECTION names a theme.json to test with beside Denial's own look.
import 'dart:async';
import 'dart:math';

import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pin_reach.dart';
import 'support/section_theme.dart';
import 'support/surface_scenes.dart';

/// The screen going dark and lighting up again.
class _Bridge extends DenialBridge {
  final _ambient = StreamController<bool>.broadcast(sync: true);
  var _dark = false;

  void dark(bool dark) => _ambient.add(_dark = dark);

  @override
  Stream<bool> get ambientDisplay => _ambient.stream;
  @override
  bool get ambientDisplayActive => _dark;
  @override
  bool get ambientDisplayFingerprintOnly => false;
  @override
  void ambientDisplayReady() {}
}

typedef _Swipe = ({
  int hertz,
  double speed,
  double distance,

  /// How much later than it was made a touch may come, in microseconds.
  int late,

  /// One frame that takes this long, in milliseconds.
  int stall,

  /// How long the screen has been lighting up, in milliseconds; null at rest.
  int? woken,

  /// A frame, in microseconds.
  int frame,
});

_Swipe _any(Random random) {
  T pick<T>(List<T> from) => from[random.nextInt(from.length)];
  while (true) {
    final swipe = (
      hertz: pick([60, 120, 240, 960]),
      speed: pick([500.0, 900.0, 1500.0, 3000.0]),
      distance: pick([230.0, 350.0, 500.0]),
      late: pick([0, 0, 2400, 6400]),
      stall: pick([0, 0, 25, 60, 120]),
      woken: pick<int?>([null, 0, 40, 120, 250, 400]),
      frame: pick([6944, 8333, 16667]),
    );
    if (swipe.distance / swipe.speed >= 0.15) return swipe;
  }
}

/// Moves a finger up from [at] as [swipe] says, frame by frame.
Future<void> _move(
  WidgetTester tester,
  Offset at,
  _Swipe swipe,
  Random random,
) async {
  final finger = TestPointer(1, PointerDeviceKind.touch, 1);
  final (:frame, :distance, :speed, :stall, :late, :hertz, woken: _) = swipe;
  await tester.pump(Duration(microseconds: frame));
  // A frame is stamped with when it shows, a touch with when it was made.
  final start =
      SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds -
      frame;
  Duration stamp(int after) => Duration(microseconds: start + after);
  final whole = (distance / speed * 1e6).round();
  final touches = <(int, PointerEvent)>[
    (0, finger.down(at, timeStamp: stamp(0))),
    for (var after = 1000000 ~/ hertz; after < whole; after += 1000000 ~/ hertz)
      (
        after,
        finger.move(
          at - Offset(0, distance * after / whole),
          timeStamp: stamp(after),
        ),
      ),
    (whole, finger.move(at - Offset(0, distance), timeStamp: stamp(whole))),
    (whole + 1000, finger.up(timeStamp: stamp(whole + 1000))),
  ];
  var now = 0;
  var stalled = stall == 0;
  while (touches.isNotEmpty) {
    var step = frame;
    if (!stalled && now > whole / 2) {
      stalled = true;
      step = max(frame, stall * 1000 ~/ frame * frame);
    }
    now += step;
    while (touches.isNotEmpty &&
        touches.first.$1 + 1500 + late * random.nextDouble() <= now) {
      tester.binding.handlePointerEvent(touches.removeAt(0).$2);
    }
    await tester.pump(Duration(microseconds: step));
  }
}

void main() {
  final themes = {
    'Denial': ShellDesignTokens.denial,
    'the file': ?sectionTheme(),
  };
  for (final MapEntry(key: name, value: tokens) in themes.entries) {
    for (final MapEntry(key: side, value: size) in pinSizes.entries) {
      for (final notes in [0, 2, 9]) {
        testWidgets('$name, $side, $notes notifications', (tester) async {
          final random = Random(size.width.toInt() + notes);
          final missed = <_Swipe>[];
          final gestures = GestureBinding.instance;
          final offset = gestures.samplingOffset;
          addTearDown(() => gestures.samplingOffset = offset);
          addTearDown(tester.view.display.reset);
          for (var n = 0; n < 8; n++) {
            final swipe = _any(random);
            // Off for a moment, the resampler forgets the last test's clock.
            gestures.resamplingEnabled = false;
            for (final event in const <PointerEvent>[
              PointerAddedEvent(kind: PointerDeviceKind.mouse, device: 77),
              PointerRemovedEvent(kind: PointerDeviceKind.mouse, device: 77),
            ]) {
              tester.binding.handlePointerEvent(event);
            }
            // As the shell sets it (AdaptiveTouchSamplingOffset).
            gestures.samplingOffset = Duration(
              microseconds: -(swipe.frame + 6000),
            );
            tester.view.display.refreshRate = 1e6 / swipe.frame;
            final bridge = _Bridge();
            final scene = pinScene(notes: notes);
            await pumpSurface(
              tester,
              (
                name: 'swipe',
                then: null,
                overrides: () => [
                  ...scene.overrides(),
                  denialBridgeProvider.overrideWithValue(bridge),
                ],
                build: (size, props) => Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(disableAnimations: false),
                    child: scene.build(size, props),
                  ),
                ),
              ),
              size,
              tokens,
              resampled: true,
            );
            await tester.pump(const Duration(seconds: 1));
            if (swipe.woken case final woken?) {
              bridge.dark(true);
              for (var i = 0; i < 80; i++) {
                await tester.pump(const Duration(milliseconds: 16));
              }
              bridge.dark(false);
              for (var at = 0; at < woken * 1000; at += swipe.frame) {
                await tester.pump(Duration(microseconds: swipe.frame));
              }
            }
            final pill = find.descendant(
              of: find.byWidgetPredicate(
                (widget) => '${widget.runtimeType}' == '_LockSwipePill',
              ),
              matching: find.byType(CustomPaint),
            );
            await _move(tester, tester.getCenter(pill.first), swipe, random);
            for (var i = 0; i < 90; i++) {
              await tester.pump(const Duration(milliseconds: 11));
            }
            if (digitKeys().length != 10) missed.add(swipe);
            await settleSurface(tester);
            while (tester.takeException() != null) {}
          }
          expect(missed, isEmpty);
        });
      }
    }
  }
}

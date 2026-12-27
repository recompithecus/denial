// The swipe up on the lock as a phone delivers it: raw packets, stamped in the
// screen's own clock, some late, some frames long, at rest and while the screen
// lights up again. Denial's Flutter makes a new path of them, one point a frame,
// and tells of a fast finger well past where it went down.
//
// A swipe from the pill opens the PIN pad over any number of notifications
// whenever it does over none, and one from a card scrolls the cards.
//
// SECTION names a theme.json to test with beside Denial's own look, and
// SWIPES=all takes every swipe; without it, the ones that tell most.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/widgets/lock/lock_card_edges.dart';
import 'package:denial_flutter_sdk/input.dart' show TouchOrigins;
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/foundation.dart' show mergeSort;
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

  /// How far into a frame the finger goes down, from 0 to 1.
  double phase,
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
      phase: 0.0,
    );
    if (swipe.distance / swipe.speed >= 0.15) return swipe;
  }
}

/// What else the screen gets with a swipe.
enum _With {
  nothing,

  /// A second finger, on the screen's middle, halfway through.
  finger,

  /// Many touches before it.
  crowdBefore,

  /// So many touches after its first one that its start is forgotten.
  crowdAfter,
}

/// The last finger: the engine gives each its own number.
var _finger = 0;

/// Moves a finger up from [at] as [swipe] says, frame by frame.
Future<void> _move(
  WidgetTester tester,
  Offset at,
  _Swipe swipe,
  Random random, {
  _With also = _With.nothing,
}) async {
  final finger = ++_finger;
  final (:frame, :distance, :speed, :stall, :late, :hertz, :phase, woken: _) =
      swipe;
  await tester.pump(Duration(microseconds: frame));
  // A frame is stamped with when it shows, a touch with when it was made.
  final start =
      SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds -
      frame;
  final off = (frame * phase).round();
  var last = at;
  ui.PointerData touch(ui.PointerChange change, int after, double up) {
    final to = at - Offset(0, up);
    final by = to - last;
    last = to;
    return ui.PointerData(
      viewId: tester.view.viewId,
      timeStamp: Duration(microseconds: start + off + after),
      change: change,
      device: 1,
      pointerIdentifier: finger,
      physicalX: to.dx,
      physicalY: to.dy,
      physicalDeltaX: by.dx,
      physicalDeltaY: by.dy,
      buttons: change == ui.PointerChange.up ? 0 : 1,
    );
  }

  final whole = (distance / speed * 1e6).round();
  final touches = <(int, ui.PointerData)>[
    (0, touch(ui.PointerChange.add, 0, 0)),
    (0, touch(ui.PointerChange.down, 0, 0)),
    for (var after = 1000000 ~/ hertz; after < whole; after += 1000000 ~/ hertz)
      (after, touch(ui.PointerChange.move, after, distance * after / whole)),
    (whole, touch(ui.PointerChange.move, whole, distance)),
    (whole + 1000, touch(ui.PointerChange.up, whole + 1000, distance)),
    (whole + 1000, touch(ui.PointerChange.remove, whole + 1000, distance)),
  ];
  if (also == _With.finger) {
    final second = ++_finger;
    final middle = tester.view.physicalSize.center(Offset.zero);
    ui.PointerData other(ui.PointerChange change, int after) => ui.PointerData(
      viewId: tester.view.viewId,
      timeStamp: Duration(microseconds: start + off + after),
      change: change,
      device: 2,
      pointerIdentifier: second,
      physicalX: middle.dx,
      physicalY: middle.dy,
      buttons: change == ui.PointerChange.up ? 0 : 1,
    );
    touches
      ..add((whole ~/ 2, other(ui.PointerChange.add, whole ~/ 2)))
      ..add((whole ~/ 2, other(ui.PointerChange.down, whole ~/ 2)))
      ..add((whole + 2000, other(ui.PointerChange.up, whole + 2000)))
      ..add((whole + 2000, other(ui.PointerChange.remove, whole + 2000)));
    mergeSort(touches, compare: (a, b) => a.$1.compareTo(b.$1));
  }
  void crowd() => TouchOrigins.observePacket(
    ui.PointerDataPacket(
      data: [
        for (var i = 0; i < 20; i++)
          ui.PointerData(
            viewId: tester.view.viewId,
            change: ui.PointerChange.down,
            pointerIdentifier: ++_finger,
          ),
      ],
    ),
  );
  if (also == _With.crowdBefore) crowd();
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
        touches.first.$1 + off + 1500 + late * random.nextDouble() <= now) {
      final data = touches.removeAt(0).$2;
      ui.PlatformDispatcher.instance.onPointerDataPacket!(
        ui.PointerDataPacket(data: [data]),
      );
      if (also == _With.crowdAfter && data.change == ui.PointerChange.down) {
        crowd();
      }
    }
    await tester.pump(Duration(microseconds: step));
  }
}

/// The lock with [notes], and [swipe] on it from where [from] says. Answers
/// whether the PIN pad opened, and how far the cards moved.
Future<({bool opened, double scrolled})> _swiped(
  WidgetTester tester,
  _Swipe swipe,
  Size size,
  ShellDesignTokens tokens,
  int notes, {
  required Offset? Function() from,
  required Random random,
  _With also = _With.nothing,
}) async {
  final gestures = GestureBinding.instance;
  // Off for a moment, the resampler forgets the last test's clock.
  gestures.resamplingEnabled = false;
  for (final event in const <PointerEvent>[
    PointerAddedEvent(kind: PointerDeviceKind.mouse, device: 77),
    PointerRemovedEvent(kind: PointerDeviceKind.mouse, device: 77),
  ]) {
    tester.binding.handlePointerEvent(event);
  }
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
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: scene.build(size, props),
        ),
      ),
    ),
    size,
    tokens,
    resampled: true,
  );
  await tester.pump(const Duration(seconds: 1));
  if (swipe.woken != null) {
    bridge.dark(true);
    for (var at = 0; at < 1280000; at += swipe.frame) {
      await tester.pump(Duration(microseconds: swipe.frame));
    }
  }
  // After its first touch the resampler goes by the screen's frames, no longer
  // by the wall clock. This one touches nothing.
  for (final change in [ui.PointerChange.add, ui.PointerChange.remove]) {
    ui.PlatformDispatcher.instance.onPointerDataPacket!(
      ui.PointerDataPacket(
        data: [
          ui.PointerData(
            viewId: tester.view.viewId,
            timeStamp: SchedulerBinding.instance.currentSystemFrameTimeStamp,
            change: change,
            device: 78,
          ),
        ],
      ),
    );
    // It has to last for some frames.
    for (var i = 0; i < 4; i++) {
      await tester.pump(Duration(microseconds: swipe.frame));
    }
  }
  if (swipe.woken case final woken?) {
    bridge.dark(false);
    for (var at = 0; at < woken * 1000; at += swipe.frame) {
      await tester.pump(Duration(microseconds: swipe.frame));
    }
  }
  // As the shell sets it for such a panel (AdaptiveTouchSamplingOffset).
  gestures.samplingOffset = Duration(microseconds: -(swipe.frame + 6000));
  double offset() => _cards()?.pixels ?? 0;
  final before = offset();
  var most = 0.0;
  if (from() case final at?) {
    await _move(tester, at, swipe, random, also: also);
    most = (offset() - before).abs();
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 11));
      most = max(most, (offset() - before).abs());
    }
  }
  final opened = digitKeys().length == 10;
  await settleSurface(tester);
  // Its pictures are freed only when real time passes.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 2)),
  );
  while (tester.takeException() != null) {}
  return (opened: opened, scrolled: most);
}

Finder _list() => find.descendant(
  of: find.byType(LockCardList),
  matching: find.byType(Scrollable),
);

ScrollPosition? _cards() {
  final found = _list().evaluate().firstOrNull;
  if (found is! StatefulElement) return null;
  return (found.state as ScrollableState).position;
}

Offset _pill(WidgetTester tester) => tester.getCenter(
  find
      .descendant(
        of: find.byWidgetPredicate(
          (widget) => '${widget.runtimeType}' == '_LockSwipePill',
        ),
        matching: find.byType(CustomPaint),
      )
      .first,
);

/// One swipe of the grid: [ms] long, over a screen of [frames] a second.
_Swipe _straight(
  Size size, {
  required int frames,
  required int ms,
  required int? woken,
  required double phase,
}) {
  final distance = min(512.0, size.height - 60);
  return (
    hertz: 240,
    speed: distance / ms * 1000,
    distance: distance,
    late: 0,
    stall: 0,
    woken: woken,
    frame: 1000000 ~/ frames,
    phase: phase,
  );
}

/// Every swipe of the grid: from the pill it ends over notifications as it does
/// over none, and from a card it scrolls. Answers those that did not.
Future<List<String>> _grid(
  WidgetTester tester,
  String name,
  String side,
  Size size,
  ShellDesignTokens tokens,
  int frames,
  int? woken,
) async {
  final all = _all;
  final random = Random(1);
  final faults = <String>[];
  for (final ms in _all ? [40, 60, 75, 88, 98, 120, 200] : [40, 88]) {
    for (final phase in all ? [0.0, 0.2, 0.4, 0.6, 0.8] : [0.0, 0.6]) {
      final swipe = _straight(
        size,
        frames: frames,
        ms: ms,
        woken: woken,
        phase: phase,
      );
      for (final up in all ? [4.0, 12.0, 40.0] : [12.0, 40.0]) {
        Offset pill() => Offset(_pill(tester).dx, size.height - up);
        final opened = <int, bool>{};
        for (final notes in all ? [0, 2, 14] : [0, 14]) {
          final result = await _swiped(
            tester,
            swipe,
            size,
            tokens,
            notes,
            from: pill,
            random: random,
          );
          opened[notes] = result.opened;
          if (all) {
            debugPrint(
              'ROW $name,$side,$frames,$ms,$phase,$up,${woken ?? 'rest'},'
              '$notes,${result.opened},${result.scrolled.round()}',
            );
          }
          if (result.opened != opened[0] || result.scrolled > 0) {
            faults.add(
              '$ms ms at $phase from $up, woken $woken, $notes: $result',
            );
          }
        }
      }
      // And from the cards' lowest place over the pill's strip.
      var room = false;
      Offset? place;
      final card = await _swiped(
        tester,
        swipe,
        size,
        tokens,
        14,
        from: () {
          final cards = _cards();
          if (cards == null) return null;
          room =
              cards.axisDirection == AxisDirection.down &&
              cards.extentAfter > 1;
          final list = tester.getRect(_list().first);
          return place = Offset(
            list.center.dx,
            // The last card fades out in the list's margin.
            min(list.bottom - 30, size.height - 56),
          );
        },
        random: random,
      );
      if (!room) continue;
      final bare = await _swiped(
        tester,
        swipe,
        size,
        tokens,
        0,
        from: () => place,
        random: random,
      );
      if (all) {
        debugPrint(
          'CARD $name,$side,$frames,$ms,$phase,${place!.dy.round()},'
          '${woken ?? 'rest'},${bare.opened},${card.opened},'
          '${card.scrolled.round()}',
        );
      }
      if (card.opened || bare.opened && card.scrolled < 1) {
        faults.add('$ms ms at $phase from a card, woken $woken: $card');
      }
    }
  }
  return faults;
}

final _all = Platform.environment['SWIPES'] == 'all';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // As the shell does (runDenialShell), without its offset that learns: every
  // swipe is sampled alike here.
  final next = ui.PlatformDispatcher.instance.onPointerDataPacket!;
  ui.PlatformDispatcher.instance.onPointerDataPacket = (packet) {
    TouchOrigins.observePacket(packet);
    next(packet);
  };
  final themes = {
    'Denial': ShellDesignTokens.denial,
    'the file': ?sectionTheme(),
  };
  final sizes = {...pinSizes, 'a tablet turned': const Size(1280, 800)};
  setUp(() {
    final gestures = GestureBinding.instance;
    final offset = gestures.samplingOffset;
    addTearDown(() => gestures.samplingOffset = offset);
  });
  for (final MapEntry(key: name, value: tokens) in themes.entries) {
    for (final MapEntry(key: side, value: size) in sizes.entries) {
      for (final notes in [0, 2, 9]) {
        testWidgets('$name, $side, $notes notifications', (tester) async {
          addTearDown(tester.view.display.reset);
          final random = Random(size.width.toInt() + notes);
          final missed = <_Swipe>[];
          for (var n = 0; n < 8; n++) {
            final swipe = _any(random);
            final (:opened, scrolled: _) = await _swiped(
              tester,
              swipe,
              size,
              tokens,
              notes,
              from: () => _pill(tester),
              random: random,
            );
            if (!opened) missed.add(swipe);
          }
          expect(missed, isEmpty);
        });
      }
      // At 60 Hz it is told of some 70 px above the bottom.
      testWidgets('$name, $side: 88 ms on 60 Hz, just woken, whatever else '
          'touches', (tester) async {
        addTearDown(tester.view.display.reset);
        final faults = <String>[];
        for (final also in _With.values) {
          for (final phase in [0.0, 0.2, 0.4, 0.6, 0.8]) {
            final results = <({bool opened, double scrolled})>[];
            for (final notes in [0, 14]) {
              results.add(
                await _swiped(
                  tester,
                  _straight(size, frames: 60, ms: 88, woken: 0, phase: phase),
                  size,
                  tokens,
                  notes,
                  from: () => Offset(_pill(tester).dx, size.height - 12),
                  random: Random(1),
                  also: also,
                ),
              );
            }
            debugPrint('ALSO $name,$side,${also.name},$phase,$results');
            final [none, cards] = results;
            if (none.opened != cards.opened ||
                also != _With.finger && !cards.opened ||
                cards.scrolled > 0) {
              faults.add('${also.name} at $phase: $none, over cards $cards');
            }
          }
        }
        expect(faults, isEmpty);
      });
      for (final frames in [60, 90, 120]) {
        for (final woken in _all ? [null, 0] : [0]) {
          testWidgets(
            '$name, $side, $frames frames a second, '
            '${woken == null ? 'at rest' : 'just woken'}: over cards as over none',
            (tester) async {
              addTearDown(tester.view.display.reset);
              final faults = await _grid(
                tester,
                name,
                side,
                size,
                tokens,
                frames,
                woken,
              );
              expect(faults, isEmpty);
            },
            timeout: const Timeout(Duration(minutes: 30)),
          );
        }
      }
    }
  }
}

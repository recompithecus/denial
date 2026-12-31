// A finger is told of where it is by the time of a frame. TouchOrigins knows
// where it went down, from the packets as the shell gets them.
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/src/core/denial_shell_bootstrap.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AdaptiveTouchSamplingOffset.install();

  /// A finger from [from] up by 400 in 40 ms, over frames of 16 ms.
  Future<void> flick(WidgetTester tester, int finger, Offset from) async {
    final ratio = tester.view.devicePixelRatio;
    final start = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    void send(ui.PointerChange change, int ms) {
      final at = (from - Offset(0, 10.0 * ms)) * ratio;
      ui.PlatformDispatcher.instance.onPointerDataPacket!(
        ui.PointerDataPacket(
          data: [
            ui.PointerData(
              viewId: tester.view.viewId,
              timeStamp: start + Duration(milliseconds: ms),
              change: change,
              device: 1,
              pointerIdentifier: finger,
              physicalX: at.dx,
              physicalY: at.dy,
              buttons: change == ui.PointerChange.up ? 0 : 1,
            ),
          ],
        ),
      );
    }

    send(ui.PointerChange.add, 0);
    send(ui.PointerChange.down, 0);
    for (var ms = 4; ms <= 40; ms += 4) {
      send(ui.PointerChange.move, ms);
    }
    send(ui.PointerChange.up, 40);
    send(ui.PointerChange.remove, 40);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('a fast finger is known by where it went down', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    GestureBinding.instance.samplingOffset = const Duration(milliseconds: -4);
    final origins = <Offset?>[];
    final told = <Offset>[];
    // The view is 400 x 600, and the listener's corner lies at (20, 50).
    await tester.pumpWidget(
      Padding(
        padding: const EdgeInsets.only(left: 20, top: 50),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            told.add(event.localPosition);
            origins.add(TouchOrigins.localOf(event));
          },
          child: const SizedBox.expand(),
        ),
      ),
    );
    await flick(tester, 1, const Offset(100, 550));
    await flick(tester, 2, const Offset(100, 590));
    expect(origins, const [Offset(80, 500), Offset(80, 540)]);
    expect(told.first.dy, lessThan(490), reason: 'Flutter tells of it late.');
  });

  testWidgets('without its packet, only a touch that is not changed is known', (
    tester,
  ) async {
    final origins = <Offset?>[];
    await tester.pumpWidget(
      Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => origins.add(TouchOrigins.localOf(event)),
        child: const SizedBox.expand(),
      ),
    );
    final gestures = GestureBinding.instance;
    addTearDown(() => gestures.resamplingEnabled = true);
    gestures.resamplingEnabled = false;
    await tester.tapAt(const Offset(30, 40), pointer: 77);
    gestures.resamplingEnabled = true;
    await tester.tapAt(
      const Offset(30, 40),
      pointer: 78,
      kind: PointerDeviceKind.mouse,
    );
    expect(origins, const [Offset(30, 40), Offset(30, 40)]);
    origins.clear();
    await tester.tapAt(const Offset(30, 40), pointer: 79);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(origins, [null]);
  });
}

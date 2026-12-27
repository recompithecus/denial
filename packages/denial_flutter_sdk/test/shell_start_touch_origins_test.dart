// A shell starts through runDenialShell. From its first touch on, it knows
// where a finger went down, or a swipe up on the lock would now and then
// scroll the notifications.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/shell.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a started shell knows where its first finger went down', (
    tester,
  ) async {
    final origins = <Offset?>[];
    // The start sets one of its own, which a test may not leave.
    final errors = ErrorWidget.builder;
    await tester.runAsync(
      () => runDenialShell(
        shell: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) => origins.add(TouchOrigins.localOf(event)),
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    final ratio = tester.view.devicePixelRatio;
    final start = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    const from = Offset(100, 590);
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
              pointerIdentifier: 1,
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
    expect(origins, const [from]);
    await tester.pumpWidget(const SizedBox());
    ErrorWidget.builder = errors;
  });

  test('only runDenialShell starts a shell and takes the packets', () {
    final starts = <String>[];
    final takes = <String>[];
    for (final root in ['../../dart_shell/lib', '..', '../../plugins']) {
      for (final file
          in Directory(root)
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()
              .where((file) => file.path.endsWith('.dart'))) {
        if (!file.path.contains('/lib/')) continue;
        final source = file.readAsStringSync();
        final name = file.uri.pathSegments.last;
        if (RegExp(r'\brun(?:App|Widget)\(').hasMatch(source)) starts.add(name);
        if (RegExp(r'\bonPointerDataPacket\s*=[^=]').hasMatch(source)) {
          takes.add(name);
        }
      }
    }
    // The benchmark draws no lock.
    expect(starts.toSet(), {
      'denial_shell_bootstrap.dart',
      'glass_offscreen_benchmark.dart',
    });
    expect(takes, ['denial_shell_bootstrap.dart']);
  });
}

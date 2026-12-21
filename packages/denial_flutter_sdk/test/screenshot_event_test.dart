import 'dart:typed_data';

import 'package:denial_flutter_sdk/src/platform/denial_screenshot_event.dart';
import 'package:denial_wire_protocol/denial_denial.wire_generated.dart' as wire;
import 'package:test/test.dart';

/// A ShellAction as deniald sends it, through the bytes of an envelope.
({int requestId, wire.ShellAction action}) _received(
  wire.ShellActionObjectBuilder action, {
  int requestId = 0,
}) {
  final bytes = wire.EnvelopeObjectBuilder(
    protocolVersion: 1,
    sequence: 1,
    requestId: requestId,
    payloadType: wire.PayloadTypeId.ShellAction,
    payload: action,
  ).toBytes('DENW');
  final envelope = wire.Envelope(Uint8List.fromList(bytes));
  return (
    requestId: envelope.requestId,
    action: envelope.payload as wire.ShellAction,
  );
}

wire.ShellActionObjectBuilder _saved({
  String path =
      '/home/simon/Pictures/Screenshots/Screenshot-1765900000-120.png',
  double width = 200.25,
  double scale = 3,
  int pixelWidth = 601,
  int clipboardItemId = 0x100000007,
  int? monitorId = 3,
}) => wire.ShellActionObjectBuilder(
  action: wire.ShellActionKind.ScreenshotSaved,
  monitorId: monitorId ?? -1,
  hasMonitorId: monitorId != null,
  screenshot: wire.SavedScreenshotObjectBuilder(
    path: path,
    rect: wire.WireRectObjectBuilder(x: 12.5, y: 40, width: width, height: 120),
    scale: scale,
    pixelWidth: pixelWidth,
    pixelHeight: 360,
    clipboardItemId: clipboardItemId,
    region: true,
  ),
);

void main() {
  test('a saved screenshot carries its file, area and clipboard item', () {
    final received = _received(_saved());
    final event = decodeScreenshotEvent(received.requestId, received.action);

    expect(event, isA<DenialScreenshotSaved>());
    final saved = event! as DenialScreenshotSaved;
    expect(
      saved.path,
      '/home/simon/Pictures/Screenshots/Screenshot-1765900000-120.png',
    );
    expect(
      [saved.left, saved.top, saved.width, saved.height],
      [12.5, 40, 200.25, 120],
    );
    expect(saved.scale, 3);
    expect([saved.pixelWidth, saved.pixelHeight], [601, 360]);
    expect(saved.clipboardItemId, 0x100000007);
    expect(saved.monitorId, 3);
    expect(saved.region, isTrue);
  });

  test('a whole-screen capture has no monitor and may miss the clipboard', () {
    final received = _received(_saved(monitorId: null, clipboardItemId: 0));
    final saved =
        decodeScreenshotEvent(received.requestId, received.action)!
            as DenialScreenshotSaved;

    expect(saved.monitorId, isNull);
    expect(saved.clipboardItemId, isNull);
  });

  test('a saved screenshot the shell could not open or place is dropped', () {
    for (final action in [
      _saved(path: 'Pictures/relative.png'),
      _saved(width: 0),
      _saved(width: double.nan),
      _saved(scale: 0),
      _saved(pixelWidth: 0),
      wire.ShellActionObjectBuilder(
        action: wire.ShellActionKind.ScreenshotSaved,
      ),
    ]) {
      final received = _received(action);
      expect(
        decodeScreenshotEvent(received.requestId, received.action),
        isNull,
      );
    }
  });

  test('a pending screenshot names the request to answer', () {
    final pending = _received(
      wire.ShellActionObjectBuilder(
        action: wire.ShellActionKind.ScreenshotPending,
      ),
      requestId: 41,
    );
    final event = decodeScreenshotEvent(pending.requestId, pending.action);
    expect(event, isA<DenialScreenshotPending>());
    expect((event! as DenialScreenshotPending).requestId, 41);

    final unanswerable = _received(
      wire.ShellActionObjectBuilder(
        action: wire.ShellActionKind.ScreenshotPending,
      ),
    );
    expect(
      decodeScreenshotEvent(unanswerable.requestId, unanswerable.action),
      isNull,
    );
  });

  test('other shell actions carry no screenshot event', () {
    final captured = _received(
      wire.ShellActionObjectBuilder(
        action: wire.ShellActionKind.ScreenshotCaptured,
      ),
    );
    expect(decodeScreenshotEvent(captured.requestId, captured.action), isNull);
  });
}

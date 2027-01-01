import 'dart:typed_data';

import 'package:denial_flutter_sdk/src/platform/bridge/plugin_pages_client.dart';
import 'package:denial_flutter_sdk/src/platform/bridge/context.dart';
import 'package:denial_flutter_sdk/src/platform/bridge/platform_transport.dart';
import 'package:denial_flutter_sdk/src/platform/denial_wire.dart' as wire;
import 'package:flutter_test/flutter_test.dart';

/// A request as deniald sends it, through the codec that refuses payloads the
/// shell does not take.
wire.PluginPageRequest _request(
  wire.DenialWireCodec codec,
  wire.PluginPageRequestObjectBuilder request,
) {
  final bytes = wire.EnvelopeObjectBuilder(
    protocolVersion: 1,
    sequence: 1,
    requestId: 7,
    payloadType: wire.PayloadTypeId.PluginPageRequest,
    payload: request,
  ).toBytes('DENW');
  return codec.decodeStructured(ByteData.sublistView(bytes))!.payload
      as wire.PluginPageRequest;
}

void main() {
  test('a press and a read become events, and half a press none', () async {
    final context = BridgeContext(
      BridgePlatformTransport((_, _) => null, (_, _) {}),
      useControlSocket: false,
    );
    final client = BridgePluginPagesClient(context);
    final events = <DenialPluginPageEvent>[];
    client.events.listen(events.add);

    final press = _request(
      context.codec,
      wire.PluginPageRequestObjectBuilder(
        kind: wire.PluginPageRequestKind.Act,
        page: 'page',
        row: 'row',
        action: 'refill',
        pressId: 'press',
      ),
    );
    client.handleRequest(7, press);
    client.handleRequest(0, press);
    client.handleRequest(
      7,
      _request(
        context.codec,
        wire.PluginPageRequestObjectBuilder(
          kind: wire.PluginPageRequestKind.Act,
          page: 'page',
        ),
      ),
    );
    client.handleRequest(
      0,
      _request(context.codec, wire.PluginPageRequestObjectBuilder()),
    );
    expect(events, hasLength(2));
    final first = events.first as DenialPluginPagePress;
    expect(
      (first.requestId, first.page, first.row, first.action, first.pressId),
      (7, 'page', 'row', 'refill', 'press'),
    );
    expect(events.last, isA<DenialPluginPagesRead>());
    client.dispose();
  });

  test('an answer names its request', () {
    final codec = wire.DenialWireCodec();
    expect(
      codec.encodePluginPageResponse(0, wire.PluginPageOutcome.Done, ''),
      isNull,
    );
    final envelope = wire.Envelope(
      codec.encodePluginPageResponse(
        7,
        wire.PluginPageOutcome.Refused,
        'Not now.',
      )!,
    );
    expect(envelope.requestId, 7);
    final response = envelope.payload as wire.PluginPageResponse;
    expect(response.outcome, wire.PluginPageOutcome.Refused);
    expect(response.message, 'Not now.');
  });
}

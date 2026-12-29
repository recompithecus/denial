import 'package:denial_flutter_sdk/src/platform/denial_wire.dart' as wire;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a reply crosses to deniald whole or not at all', () {
    final codec = wire.DenialWireCodec();
    const reply = wire.DesktopNotificationCommandKind.Reply;
    for (final text in ['On my way\nin 5', 'é' * 2048]) {
      final bytes = codec.encodeNotificationCommand(reply, 7, replyText: text);
      final command =
          wire.Envelope(bytes!).payload as wire.DesktopNotificationCommand;
      expect(command.kind, reply);
      expect(command.notificationId, 7);
      expect(command.replyText, text);
      expect(command.actionKey, isNull);
    }
    for (final text in [null, '', ' \n', 'a\u0000b', '${'é' * 2048}!']) {
      expect(
        codec.encodeNotificationCommand(reply, 7, replyText: text),
        isNull,
        reason: 'refused, not cut',
      );
    }
    expect(
      codec.encodeNotificationCommand(
        wire.DesktopNotificationCommandKind.Dismiss,
        7,
        replyText: 'Yes',
      ),
      isNull,
    );
  });
}

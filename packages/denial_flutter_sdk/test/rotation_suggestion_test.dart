import 'dart:typed_data';

import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = 'denial/rotation_suggestion';

ByteData _bytes(List<int> values) =>
    ByteData.sublistView(Uint8List.fromList(values));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('decodes the offered and held ways', () {
    expect(
      RotationSuggestion.decode(_bytes([1, 0])),
      const RotationSuggestion(held: 0, offered: 1),
    );
    expect(
      RotationSuggestion.decode(_bytes([0xff, 3])),
      const RotationSuggestion(held: 3),
    );
    // Malformed packets offer nothing.
    for (final bad in [
      <int>[],
      [1],
      [1, 4],
      [1, 0, 0],
    ]) {
      expect(RotationSuggestion.decode(_bytes(bad)), RotationSuggestion.none);
    }
    expect(RotationSuggestion.decode(null), RotationSuggestion.none);
  });

  test('follows deniald and sends the way to hold', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final sent = <List<int>>[];
    messenger.setMockMessageHandler(_channel, (data) async {
      sent.add(
        data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      return null;
    });
    addTearDown(() => messenger.setMockMessageHandler(_channel, null));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(rotationSuggestionProvider, (_, _) {});
    expect(container.read(rotationSuggestionProvider), RotationSuggestion.none);

    await messenger.handlePlatformMessage(_channel, _bytes([3, 0]), (_) {});
    expect(
      container.read(rotationSuggestionProvider),
      const RotationSuggestion(held: 0, offered: 3),
    );

    await container.read(rotationSuggestionProvider.notifier).hold(3);
    expect(sent, [
      [3],
    ]);
  });
}

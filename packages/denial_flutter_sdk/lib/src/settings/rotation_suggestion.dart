import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// While rotation is locked and the phone is held another way, Denial says
/// which way: a rotate button may offer to turn the screen to it. The lock
/// stays on and holds the new way.
///
/// Ways are quarter turns of the output transform, as Denial's
/// `rotationLock.orientation / 90`: 1 is a quarter turn counter-clockwise.
@immutable
class RotationSuggestion {
  const RotationSuggestion({this.held = 0, this.offered});

  /// Nothing to offer: unlocked, held the way the lock holds, or no screen
  /// that turns with the sensor is on.
  static const RotationSuggestion none = RotationSuggestion();

  /// The way the lock holds the screen now.
  final int held;

  /// The way the phone is held, when it is not [held].
  final int? offered;

  /// Reads deniald's `[offered, held]` packet; anything else is [none].
  factory RotationSuggestion.decode(ByteData? data) {
    if (data == null || data.lengthInBytes != 2) return none;
    final offered = data.getUint8(0);
    final held = data.getUint8(1);
    if (held > 3) return none;
    return RotationSuggestion(
      held: held,
      offered: offered <= 3 ? offered : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RotationSuggestion &&
      other.held == held &&
      other.offered == offered;

  @override
  int get hashCode => Object.hash(held, offered);

  @override
  String toString() => 'RotationSuggestion(held: $held, offered: $offered)';
}

final rotationSuggestionProvider =
    NotifierProvider<RotationSuggestionController, RotationSuggestion>(
      RotationSuggestionController.new,
    );

class RotationSuggestionController extends Notifier<RotationSuggestion> {
  static const _channel = BasicMessageChannel<ByteData>(
    'denial/rotation_suggestion',
    BinaryCodec(),
  );

  @override
  RotationSuggestion build() {
    _channel.setMessageHandler((data) async {
      if (ref.mounted) state = RotationSuggestion.decode(data);
      return ByteData(0);
    });
    ref.onDispose(() => _channel.setMessageHandler(null));
    return RotationSuggestion.none;
  }

  /// Asks Denial to hold [offered]. Denial holds it only while it is still
  /// the way the phone is held; the screen then turns with its own motion.
  Future<void> hold(int offered) async {
    await _channel.send(ByteData.sublistView(Uint8List.fromList([offered])));
  }
}

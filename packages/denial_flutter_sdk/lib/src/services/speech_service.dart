import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Dictation through a speech provider on the session bus: the
/// `org.denialwm.Speech1` contract (docs/protocol/speech-v1.md). The shell
/// never opens the microphone; the provider listens and sends words back.
abstract interface class SpeechProvider {
  /// Whether a provider owns the service name or can be activated.
  Future<bool> available();

  /// Starts a session in automatic mode; returns its number.
  Future<int> start();

  /// Ends the session: every phrase heard arrives as [SpeechFinal].
  Future<void> stop();

  /// Ends the session and drops the phrase still open.
  Future<void> cancel();

  /// The provider's signals, for every session.
  Stream<SpeechEvent> get events;

  void dispose();
}

/// One signal from the provider, for [session].
sealed class SpeechEvent {
  const SpeechEvent(this.session);

  final int session;
}

/// The words heard so far in [phrase]; a later event for it replaces them.
final class SpeechPartial extends SpeechEvent {
  const SpeechPartial(super.session, this.phrase, this.text);

  final int phrase;
  final String text;
}

/// A finished [phrase], to type at the caret.
final class SpeechFinal extends SpeechEvent {
  const SpeechFinal(super.session, this.phrase, this.text);

  final int phrase;
  final String text;
}

/// The microphone's level, RMS 0–1.
final class SpeechLevel extends SpeechEvent {
  const SpeechLevel(super.session, this.level);

  final double level;
}

/// The session cannot go on: [code] is one of the contract's error codes.
final class SpeechError extends SpeechEvent {
  const SpeechError(super.session, this.code);

  final String code;
}

/// The session ended, for [reason].
final class SpeechStopped extends SpeechEvent {
  const SpeechStopped(super.session, this.reason);

  final String reason;
}

final speechProviderProvider = Provider<SpeechProvider>((ref) {
  final provider = DBusSpeechProvider();
  ref.onDispose(provider.dispose);
  return provider;
});

/// [SpeechProvider] over the session bus.
class DBusSpeechProvider implements SpeechProvider {
  DBusSpeechProvider({DBusClient? bus}) : _bus = bus ?? DBusClient.session();

  static const name = 'org.denialwm.Speech';
  static const interface = 'org.denialwm.Speech1';
  static final path = DBusObjectPath('/org/denialwm/Speech');

  final DBusClient _bus;
  late final _object = DBusRemoteObject(_bus, name: name, path: path);
  late final Stream<SpeechEvent> _events = DBusSignalStream(
    _bus,
    interface: interface,
    path: path,
  ).map(_event).where((event) => event != null).cast<SpeechEvent>()
      .asBroadcastStream();

  @override
  Stream<SpeechEvent> get events => _events;

  @override
  Future<bool> available() async {
    try {
      if (await _bus.nameHasOwner(name)) return true;
      return (await _bus.listActivatableNames()).contains(name);
    } on Object {
      return false;
    }
  }

  @override
  Future<int> start() async {
    final reply = await _object.callMethod(
      interface,
      'Start',
      [
        DBusDict.stringVariant({'mode': const DBusString('automatic')}),
      ],
      replySignature: DBusSignature('u'),
    );
    return reply.values.first.asUint32();
  }

  @override
  Future<void> stop() => _call('Stop');

  @override
  Future<void> cancel() => _call('Cancel');

  Future<void> _call(String method) async {
    try {
      await _object.callMethod(
        interface,
        method,
        const [],
        replySignature: DBusSignature(''),
      );
    } on DBusMethodResponseException {
      // NotRunning: the session already ended.
    }
  }

  static SpeechEvent? _event(DBusSignal signal) {
    final v = signal.values;
    try {
      final session = v.first.asUint32();
      return switch (signal.name) {
        'Partial' => SpeechPartial(session, v[1].asUint32(), v[2].asString()),
        'Final' => SpeechFinal(session, v[1].asUint32(), v[2].asString()),
        'Level' => SpeechLevel(session, v[1].asDouble()),
        'Error' => SpeechError(session, v[1].asString()),
        'Stopped' => SpeechStopped(session, v[1].asString()),
        _ => null,
      };
    } on Object {
      return null;
    }
  }

  @override
  void dispose() {
    unawaited(_bus.close());
  }
}

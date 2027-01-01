import 'dart:async';

import 'package:denial_flutter_sdk/system_services.dart';

/// A speech provider for tests: it records calls, and [send] plays a
/// signal. Sessions are numbered from 1.
class FakeSpeech implements SpeechProvider {
  FakeSpeech({this.isAvailable = true});

  final bool isAvailable;
  final calls = <String>[];
  bool failStart = false;
  int _session = 0;
  final _events = StreamController<SpeechEvent>.broadcast(sync: true);

  void send(SpeechEvent event) => _events.add(event);

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<int> start() async {
    calls.add('start');
    if (failStart) throw StateError('no provider');
    return ++_session;
  }

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> cancel() async => calls.add('cancel');

  @override
  Stream<SpeechEvent> get events => _events.stream;

  @override
  void dispose() {}
}

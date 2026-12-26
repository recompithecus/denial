import 'dart:async';

import 'package:denial_desktop/src/widgets/osk/osk_dictation.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'speech_fake.dart';

void main() {
  late FakeSpeech speech;
  late List<String> typed;
  late int starts;
  late OskDictation dictation;

  setUp(() {
    speech = FakeSpeech();
    typed = [];
    starts = 0;
    dictation = OskDictation(
      speech,
      commit: typed.add,
      onStart: () => starts++,
    );
  });

  tearDown(() => dictation.dispose());

  Future<void> listen() async {
    await dictation.toggle();
    await pumpEventQueue();
  }

  test('the mic shows only with a provider there', () async {
    await pumpEventQueue();
    expect(dictation.available, isTrue);
    final none = OskDictation(
      FakeSpeech(isAvailable: false),
      commit: (_) {},
      onStart: () {},
    );
    await pumpEventQueue();
    expect(none.available, isFalse);
    none.dispose();
  });

  test('the mic starts dictation and lets go of held keys first', () async {
    await listen();
    expect(speech.calls, ['start']);
    expect(starts, 1);
    expect(dictation.active, isTrue);
  });

  test('partials show; the words that changed are not yet stable', () async {
    await listen();
    speech.send(const SpeechPartial(1, 0, 'Running lake'));
    await pumpEventQueue();
    expect(dictation.partial, 'Running lake');
    speech.send(const SpeechPartial(1, 0, 'Running late, I'));
    await pumpEventQueue();
    expect(dictation.stableWords, 1);
    expect(typed, isEmpty);
  });

  test('a final phrase is typed at once and leaves the strip', () async {
    await listen();
    speech.send(const SpeechPartial(1, 0, 'Running late'));
    speech.send(const SpeechFinal(1, 0, 'Running late.'));
    await pumpEventQueue();
    expect(typed, ['Running late.']);
    expect(dictation.partial, isEmpty);
    expect(dictation.landed?.$2, 'Running late.');
  });

  test('signals for another session are ignored', () async {
    await listen();
    speech.send(const SpeechFinal(7, 0, 'not mine'));
    await pumpEventQueue();
    expect(typed, isEmpty);
  });

  test('the mic again stops; the session ends when the provider says', () async {
    await listen();
    await dictation.toggle();
    expect(speech.calls, ['start', 'stop']);
    expect(dictation.active, isTrue);
    speech.send(const SpeechFinal(1, 0, 'last words'));
    speech.send(const SpeechStopped(1, 'stopped'));
    await pumpEventQueue();
    expect(typed, ['last words']);
    expect(dictation.active, isFalse);
  });

  test('cancel drops the phrase in the strip only', () async {
    await listen();
    speech.send(const SpeechFinal(1, 0, 'kept'));
    speech.send(const SpeechPartial(1, 1, 'dropped'));
    await pumpEventQueue();
    await dictation.cancel();
    expect(speech.calls.last, 'cancel');
    expect(typed, ['kept']);
    expect(dictation.partial, isEmpty);
    expect(dictation.active, isFalse);
  });

  test('a key lands what was heard as it stands, then ends', () async {
    await listen();
    speech.send(const SpeechPartial(1, 0, 'half a'));
    await pumpEventQueue();
    dictation.keyEnds();
    expect(typed, ['half a']);
    expect(dictation.active, isFalse);
    expect(speech.calls.last, 'cancel');
  });

  test('levels are kept for the waveform, newest last', () async {
    await listen();
    speech.send(const SpeechLevel(1, 0.2));
    speech.send(const SpeechLevel(1, 1.7));
    await pumpEventQueue();
    expect(dictation.levels, [0.2, 1.0]);
  });

  test('error codes map to the strip\'s words', () {
    expect(OskDictation.errorFor('mic-unavailable'), OskDictationError.micOff);
    expect(OskDictation.errorFor('no-model'), OskDictationError.noModel);
    expect(
      OskDictation.errorFor('engine-timeout'),
      OskDictationError.unreachable,
    );
    expect(OskDictation.errorFor('something-new'), OskDictationError.failed);
  });

  test('an error ends dictation and clears after 5 s', () {
    fakeAsync((async) {
      // The error's timer runs in the zone the provider's signals reach.
      dictation.dispose();
      dictation = OskDictation(speech, commit: typed.add, onStart: () {});
      unawaited(dictation.toggle());
      async.flushMicrotasks();
      speech.send(const SpeechError(1, 'mic-unavailable'));
      async.flushMicrotasks();
      expect(dictation.error, OskDictationError.micOff);
      expect(dictation.active, isFalse);
      async.elapse(const Duration(seconds: 4));
      expect(dictation.error, OskDictationError.micOff);
      async.elapse(const Duration(seconds: 1));
      expect(dictation.error, isNull);
    });
  });

  test('a provider that cannot start shows an error', () async {
    speech.failStart = true;
    await listen();
    expect(dictation.active, isFalse);
    expect(dictation.error, OskDictationError.failed);
  });
}

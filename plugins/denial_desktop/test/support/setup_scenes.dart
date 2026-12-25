import 'dart:async';

import 'package:denial_desktop/src/features/setup/first_user_account.dart';
import 'package:denial_desktop/src/features/setup/first_user_setup_layer.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart'
    show PinKeypad;
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'surface_scenes.dart';

/// A made-up recovery key: no device has it.
const setupKey = '111111-222222-333333-444444-555555-666666-777777-888888';

/// The last pages of setup, which need an account made.
enum SetupPage { recovery, key, fingers, touching, touched, greeting }

/// A system that makes, encrypts and starts nothing, and says it did.
class _System extends FirstUserSystem {
  @override
  Future<bool> setZone(String helper, String zone) async => true;

  @override
  Future<FirstUserResult> make(String helper, FirstUserAccount account) async =>
      const FirstUserResult(FirstUserOutcome.made);

  @override
  Future<EncryptionResult> encrypt(
    String helper,
    String pin, {
    bool withoutTrustZone = false,
  }) async => const EncryptionResult(EncryptionOutcome.encrypted);

  @override
  Future<({String? key, String message})> recoveryKey(String helper) async =>
      (key: setupKey, message: '');

  @override
  FingerprintSettingsSession fingerprints(String helper) => _Fingers();

  @override
  Future<String?> start(String helper) => Completer<String?>().future;
}

class _Fingers extends FingerprintSettingsSession {
  _Fingers() {
    shown = this;
  }

  static _Fingers? shown;

  @override
  Future<void> authenticate(String pin) async {
    authorized = true;
  }

  @override
  void enroll(String finger) {
    enrolling = true;
    status = 'enroll-stage-passed';
    completed = 3;
    total = 8;
    notifyListeners();
  }

  void done() {
    enrolling = false;
    status = 'enroll-completed';
    completed = 8;
    fingers = const ['right-index-finger'];
    notifyListeners();
  }
}

/// No network, and no system bus to ask.
class _Offline extends NetworkConnectivityController {
  @override
  NetworkConnectivityState build() => NetworkConnectivityState.initial();
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Presses the first of [words] on the page, as its button does: on a screen
/// too small for the pages before, a finger could not.
Future<void> setupTap(WidgetTester tester, List<String> words) async {
  for (final word in words) {
    final button = find.ancestor(
      of: find.text(word),
      matching: find.byWidgetPredicate(
        (widget) => '${widget.runtimeType}' == '_SetupButton',
      ),
    );
    if (button.evaluate().isEmpty) continue;
    final press = (tester.widget(button.last) as dynamic).onPressed;
    if (press == null) throw StateError('$word cannot be pressed');
    // ignore: avoid_dynamic_calls
    press();
    await _wait(tester);
    return;
  }
  throw StateError('none of $words is on the page');
}

/// Setup on [page], through each page before it as a person goes.
SurfaceScene setupScene(SetupPage page) => (
  name: 'setup-${page.name}',
  overrides: () => [
    firstUserHelperProvider.overrideWithValue('/helper'),
    firstUserSystemProvider.overrideWithValue(_System()),
    networkConnectivityProvider.overrideWith(_Offline.new),
    fingerprintDeviceProvider.overrideWith((ref) => Stream.value(true)),
  ],
  build: (size, props) => const FirstUserSetupLayer(),
  then: (tester, size, props) => goToSetupPage(tester, page),
);

Future<void> goToSetupPage(WidgetTester tester, SetupPage page) async {
  await _wait(tester);
  // The language, the time zone and Wi-Fi.
  for (var i = 0; i < 6 && find.text('Username').evaluate().isEmpty; i++) {
    await setupTap(tester, ['Next', 'Skip']);
  }
  await tester.enterText(find.byType(EditableText).first, 'Ada');
  await tester.pump();
  await setupTap(tester, ['Next']);
  await tester.enterText(find.byType(EditableText).at(0), 'half a word');
  if (find.byType(EditableText).evaluate().length < 2) {
    // Under the edge of a low screen.
    await tester.drag(find.byType(ListView).last, const Offset(0, -200));
    await tester.pump();
  }
  await tester.enterText(find.byType(EditableText).last, 'half a word');
  await tester.pump();
  await setupTap(tester, ['Next']);
  for (var i = 0; i < 12; i++) {
    tester.widget<PinKeypad>(find.byType(PinKeypad)).onDigit(1);
    await tester.pump(const Duration(milliseconds: 300));
  }
  await _wait(tester);
  if (find.byType(EditableText).evaluate().isEmpty) {
    await setupTap(tester, ['Next']);
  }
  await tester.enterText(find.byType(EditableText).first, 'Phone');
  await tester.pump();
  await setupTap(tester, ['Finish', 'Next']);
  if (page == SetupPage.recovery) return;
  await setupTap(tester, ['Create one']);
  if (page == SetupPage.key) return;
  await readSetupKey(tester);
  await setupTap(tester, ['I wrote it down']);
  if (page == SetupPage.fingers) return;
  if (page == SetupPage.greeting) {
    await setupTap(tester, ['Skip']);
    return;
  }
  await setupTap(tester, ['Add fingerprint', 'Add']);
  if (page == SetupPage.touching) return;
  _Fingers.shown!.done();
  await _wait(tester);
}

/// Goes on in the recovery key to its end, where it does not fit.
Future<void> readSetupKey(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    if (find.text('Show the rest').evaluate().isEmpty) break;
    await setupTap(tester, ['Show the rest']);
  }
  await _wait(tester);
}

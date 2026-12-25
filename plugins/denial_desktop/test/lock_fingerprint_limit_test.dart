// After too many wrong fingers the lock screen opens its PIN keypad, which
// says why; before that a wrong finger only shows its hint.
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/surface_scenes.dart';

class _Fingers extends AuthenticationController {
  @override
  AuthenticationState build() {
    super.build();
    return const AuthenticationState(
      synchronized: true,
      locked: true,
      available: true,
      busy: false,
      attemptId: 0,
      cooldown: Duration.zero,
      statusMessage: null,
      prompt: null,
      resultMessage: null,
      resultIsError: false,
      fingerprintRejected: false,
      pinLength: 4,
    );
  }

  @override
  void begin({bool password = false}) {}

  /// A wrong finger, and with [last] the one too many.
  void reject({required bool last}) => state = state.copyWith(
    fingerprintRejected: true,
    fingerprintExhausted: last,
    fingerprintPinRequests: state.fingerprintPinRequests + (last ? 1 : 0),
  );
}

Finder get _keypad => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_MobileLockPinStage',
);
final _hint = find.byKey(const ValueKey('fingerprint-rejected'));

void main() {
  testWidgets('a wrong finger shows its hint; one too many opens the keypad, '
      'which says why', (tester) async {
    final fingers = _Fingers();
    await pumpSurface(
      tester,
      (
        name: 'fingers',
        overrides: () => [
          // The lock's state is this test's own.
          ...lockOfScene('fingers', surfaceApps(0)).overrides().skip(1),
          authenticationProvider.overrideWith(() => fingers),
        ],
        build: (size, props) =>
            const LockScreenLayer(unlockProgress: kAlwaysDismissedAnimation),
        then: null,
      ),
      surfacePortrait,
      ShellDesignTokens.denial,
    );

    fingers.reject(last: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_hint, findsOneWidget);
    expect(find.text('Fingerprint not recognized'), findsOneWidget);
    expect(_keypad, findsNothing);

    fingers.reject(last: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(_keypad, findsOneWidget);
    // On the keypad, not in the hint too.
    expect(find.text('Too many failed fingerprint attempts'), findsOneWidget);
    expect(_hint, findsNothing);
    await settleSurface(tester);
  });
}

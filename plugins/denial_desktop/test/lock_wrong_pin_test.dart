// The phone's PIN pad as someone uses it: each of its ten keys takes a tap,
// the last digit sends the PIN as it was typed, and a wrong one says so and
// lets them try again at once.
//
// SECTION names a theme.json to test with beside Denial's own look.
import 'package:denial_flutter_sdk/platform.dart'
    show AuthenticationPromptStyle;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pin_reach.dart';
import 'support/section_theme.dart';
import 'support/surface_scenes.dart';

/// Deniald's side: it asks once a digit is typed, and refuses every PIN.
class _Refuses extends AuthenticationController {
  final sent = <String>[];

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
      pinLength: 10,
    );
  }

  @override
  void begin({bool password = false}) {
    final attempt = state.attemptId + 1;
    state = state.copyWith(
      busy: true,
      attemptId: attempt,
      clearResultMessage: true,
      prompt: AuthenticationPrompt(
        attemptId: attempt,
        sequence: 1,
        style: AuthenticationPromptStyle.pin,
        message: 'PIN',
      ),
    );
  }

  @override
  void respond(String response) => sent.add(response);

  void refuse() => state = state.copyWith(
    busy: false,
    clearPrompt: true,
    resultMessage: 'Authentication failed',
    resultIsError: true,
  );
}

int _filled(WidgetTester tester) =>
    (tester.widget(
          find.byWidgetPredicate(
            (widget) => '${widget.runtimeType}' == '_PinDots',
          ),
        ) as dynamic).filled
        as int;

void main() {
  final themes = {
    'Denial': ShellDesignTokens.denial,
    'the file': ?sectionTheme(),
  };
  for (final MapEntry(key: name, value: tokens) in themes.entries) {
    for (final MapEntry(key: side, value: size) in pinSizes.entries) {
      testWidgets('$name, $side: every key, and a wrong PIN', (tester) async {
        late _Refuses deniald;
        await pumpSurface(
          tester,
          pinScene(deniald: () => deniald = _Refuses()),
          size,
          tokens,
          colors: tokens.colors.dark,
        );
        Future<void> press(int digit) async {
          await tester.tapAt(rectOf(digitKeys()[digit]).center);
          await tester.pump(const Duration(milliseconds: 50));
        }

        for (var attempt = 1; attempt <= 2; attempt++) {
          for (final digit in [1, 2, 3, 4, 5, 6, 7, 8, 9]) {
            await press(digit);
            expect(_filled(tester), digit, reason: 'key $digit');
          }
          // Delete takes the last one back.
          await tester.tapAt(rectOf(iconKeys().single).center);
          await tester.pump(const Duration(milliseconds: 50));
          expect(_filled(tester), 8);
          await press(9);
          expect(find.text('Wrong PIN'), findsNothing);
          await press(0);
          expect(deniald.sent, List.filled(attempt, '1234567890'));

          deniald.refuse();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          final error = find.text('Wrong PIN');
          expect(error, findsOneWidget);
          final rect = tester.getRect(error);
          expect((Offset.zero & size).contains(rect.topLeft), isTrue);
          expect((Offset.zero & size).contains(rect.bottomRight), isTrue);
          expect(
            await drawnContrast(tester, rect),
            greaterThanOrEqualTo(3),
            reason: 'the error can be read',
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(_filled(tester), 0);
          expect(padFaults(tester, size), isEmpty);
        }
        await settleSurface(tester);
        while (tester.takeException() != null) {}
      });
    }
  }
}

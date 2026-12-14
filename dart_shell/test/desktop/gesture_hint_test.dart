import 'package:denial_desktop/src/widgets/gesture_hint.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends ShellSettingsController {
  _Settings(this.settings);

  final ShellSettings settings;

  @override
  ShellSettings build() => settings;
}

void main() {
  const pill = Key('pill');

  // The home pill's shape: the gesture's area is the parent's, the hint a
  // small mark at its bottom.
  Future<List<Offset>> dragOverThePill(
    WidgetTester tester, {
    required bool gestureHint,
  }) async {
    final drags = <Offset>[];
    final settings = const ShellSettings();
    await tester.pumpWidget(
      ProviderScope(
        key: ValueKey(gestureHint),
        overrides: [
          shellSettingsProvider.overrideWith(
            () => _Settings(
              settings.copyWith(
                appearance: settings.appearance.copyWith(
                  gestureHint: gestureHint,
                ),
              ),
            ),
          ),
        ],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (details) => drags.add(details.delta),
              child: const SizedBox(
                width: 220,
                height: 24,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: GestureHint(
                    child: SizedBox(key: pill, width: 180, height: 5),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(pill), gestureHint ? findsOneWidget : findsNothing);
    final bottom = tester.getBottomLeft(find.byType(GestureDetector));
    final rect = tester.getRect(find.byType(GestureDetector));
    expect(rect.size, const Size(220, 24));
    await tester.dragFrom(
      Offset(rect.center.dx, bottom.dy - 2),
      const Offset(0, -80),
    );
    return drags;
  }

  testWidgets('the pill is shown by default and hidden with hints off', (
    tester,
  ) async {
    expect(const ShellSettings().appearance.gestureHint, isTrue);
    final shown = await dragOverThePill(tester, gestureHint: true);
    final hidden = await dragOverThePill(tester, gestureHint: false);
    // The same drag, from where the pill was, still moves the gesture.
    expect(shown, isNotEmpty);
    expect(hidden, isNotEmpty);
    expect(
      hidden.fold(Offset.zero, (a, b) => a + b),
      shown.fold(Offset.zero, (a, b) => a + b),
    );
  });
}

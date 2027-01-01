// The lock screen under a theme that closes with words and shows every
// app: "Clear" and "Clear all" clear in one tap without asking for the
// PIN; a long list builds as it scrolls and scrolls to its last card; a
// swipe up beside the list (on the clock) still asks for the PIN; hidden
// content stays hidden in every group; Denial shows every group, and a
// theme can keep fewer.
import 'package:denial_desktop/src/widgets/lock/lock_card_edges.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/shell_closing.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'notification_closing_test.dart' show wordsTokens;
import 'support/surface_scenes.dart';

/// Words, per-app groups, and every app on the lock.
final _everyApp = ShellDesignTokens(
  id: 'every-app-test',
  notifications: wordsTokens.notifications,
  closing: wordsTokens.closing,
  lock: const ShellLockTokens(notesGroups: null),
);

/// At most three apps on the lock.
const _threeApps = ShellDesignTokens(
  id: 'three-apps-test',
  lock: ShellLockTokens(notesGroups: 3),
);

bool _pinShown(WidgetTester tester) => find
    .byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_MobileLockPinStage',
    )
    .evaluate()
    .isNotEmpty;

Finder get _cards => find.byWidgetPredicate(
  (widget) =>
      widget is MobileNotificationCard || widget is MobileNotificationAppGroup,
);

Finder get _viewport =>
    find.ancestor(of: _cards.first, matching: find.byType(Scrollable));

ScrollPosition _list(WidgetTester tester) =>
    tester.state<ScrollableState>(_viewport).position;

Future<void> _swipeUp(WidgetTester tester, Offset from, double dy) async {
  final gesture = await tester.startGesture(from);
  for (var i = 0; i < 20; i++) {
    await gesture.moveBy(Offset(0, -dy / 20));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() {
    surfaceCleared.clear();
    // These drags come as events, without the packets a changed touch is
    // known by (TouchOrigins): so they are not changed here.
    GestureBinding.instance.resamplingEnabled = false;
  });
  tearDown(() => GestureBinding.instance.resamplingEnabled = true);

  for (final (side, size) in [
    ('upright', surfacePortrait),
    ('turned', surfaceLandscape),
  ]) {
    testWidgets('$side: "Clear all" and "Clear" clear without the PIN', (
      tester,
    ) async {
      await pumpSurface(
        tester,
        lockOfScene('lock-chat', surfaceChat),
        size,
        _everyApp,
      );
      // Brought into view first: on a short list it may sit under the fold.
      await tester.ensureVisible(
        find.widgetWithText(ShellClosingWord, 'Clear all'),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(ShellClosingWord, 'Clear all'));
      await tester.pump(const Duration(seconds: 1));
      expect(surfaceCleared, ['group:Messages']);
      expect(_pinShown(tester), isFalse);
      await settleSurface(tester);
    });

    testWidgets('$side: a card\'s "Clear" clears it without the PIN', (
      tester,
    ) async {
      await pumpSurface(tester, lockChatScene(1), size, _everyApp);
      // Brought into view first: on a short list it may sit under the fold.
      await tester.ensureVisible(
        find.widgetWithText(ShellClosingWord, 'Clear'),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(ShellClosingWord, 'Clear'));
      await tester.pump(const Duration(seconds: 1));
      expect(surfaceCleared, ['group:Messages']);
      expect(_pinShown(tester), isFalse);
      await settleSurface(tester);
    });

    testWidgets('$side: twenty apps build as they scroll, to the last', (
      tester,
    ) async {
      await pumpSurface(
        tester,
        lockOfScene('lock-twenty', surfaceApps(20)),
        size,
        _everyApp,
      );
      expect(
        _cards.evaluate().length,
        lessThan(20),
        reason: 'only the cards in view are built',
      );
      final viewport = tester.getRect(_viewport);
      final list = _list(tester);
      for (var i = 0; i < 40 && list.pixels < list.maxScrollExtent; i++) {
        await _swipeUp(tester, viewport.center, 400);
        expect(_pinShown(tester), isFalse, reason: 'swipe $i scrolled');
      }
      expect(list.pixels, list.maxScrollExtent);
      final last = find.text('Note from app 19', findRichText: true);
      expect(last, findsOneWidget);
      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(viewport.bottom + 0.5),
      );
      await settleSurface(tester);
    });

    testWidgets('$side: on the clock, a swipe up asks for the PIN', (
      tester,
    ) async {
      await pumpSurface(
        tester,
        lockOfScene('lock-twenty', surfaceApps(20)),
        size,
        _everyApp,
      );
      final viewport = tester.getRect(_viewport);
      // Above the list when it spans the width (upright), beside it when it
      // takes a half (turned, Lock A): the clock's part of the screen.
      final clock = viewport.left > size.width / 4
          ? Offset(viewport.left / 2, size.height / 2)
          : Offset(size.width / 2, viewport.top - 24);
      await _swipeUp(tester, clock, 500);
      expect(_pinShown(tester), isTrue);
      expect(_list(tester).pixels, 0);
      await settleSurface(tester);
    });

    testWidgets('$side: hidden content hides every group', (tester) async {
      await pumpSurface(
        tester,
        lockOfScene('lock-hidden', surfaceApps(20), hidden: true),
        size,
        _everyApp,
      );
      expect(_cards, findsNothing);
      expect(find.textContaining('Note from app'), findsNothing);
      await settleSurface(tester);
    });

    for (final (name, tokens, count) in [
      ('Denial shows every group', ShellDesignTokens.denial, 20),
      ('a theme can keep three groups', _threeApps, 3),
    ]) {
      testWidgets('$side: $name', (tester) async {
        await pumpSurface(
          tester,
          lockOfScene('lock-twenty', surfaceApps(20)),
          size,
          tokens,
        );
        final list = tester.widget<LockCardList>(find.byType(LockCardList));
        expect(list.delegate.estimatedChildCount, count);
        await settleSurface(tester);
      });
    }
  }
}

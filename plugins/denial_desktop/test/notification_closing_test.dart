// Words in place of crosses (ShellClosingTokens.words): each word does what
// the cross did, an opened group clears in one tap, no cross is left on a
// notification, and long actions with "Clear" wrap instead of clipping.
// The lock screen's own checks are in lock_closing_test.dart.
import 'package:denial_desktop/src/state/notification_groups.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/shell_closing.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/surface_scenes.dart';

const _cards = ShellNotificationTokens(
  grouping: ShellNotificationGrouping.appGroup,
  meta: ShellNotificationMeta.afterBody,
  actionStyle: ShellNotificationActionStyle.words,
  actionsAlwaysShown: true,
  dismissButton: true,
  actionHeight: 44,
  actionMinimumWidth: 44,
  actionHorizontalInset: 0,
  actionSpacing: 22,
  bodyMaxLines: 8,
);

/// Words, with per-app groups.
const wordsTokens = ShellDesignTokens(
  id: 'words-test',
  notifications: _cards,
  closing: ShellClosingTokens(words: true),
);

/// Words, with Denial's stacked groups.
const _stackedWords = ShellDesignTokens(
  id: 'words-stacked-test',
  closing: ShellClosingTokens(words: true),
);

SurfaceScene _scene(String name) =>
    notificationGroupScenes.firstWhere((scene) => scene.name == name);

Finder _word(String text) => find.widgetWithText(ShellClosingWord, text);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(surfaceCleared.clear);

  testWidgets('a card\'s "Clear" clears it, and nothing draws a cross', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      _scene('history-grouped'),
      surfacePortrait,
      wordsTokens,
    );
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    // The Terminal card, the first single one, has no actions: "Clear" has a line of its own.
    final build = find.byType(MobileNotificationCard).first;
    expect(
      find.descendant(of: build, matching: _word('Clear')),
      findsOneWidget,
    );
    await _tap(
      tester,
      find.descendant(
        of: find.byType(MobileNotificationCard).first,
        matching: _word('Clear'),
      ),
    );
    expect(surfaceCleared, ['history:15']);
    await settleSurface(tester);
  });

  testWidgets('a group\'s "Clear all" clears it, folded and opened', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      _scene('history-grouped'),
      surfacePortrait,
      wordsTokens,
    );
    await _tap(tester, _word('Clear all'));
    expect(surfaceCleared, ['group:Messages']);

    // Opened, its head still clears it, in one tap.
    surfaceCleared.clear();
    await _tap(tester, find.text('1 more from Messages', findRichText: true));
    expect(
      find.text('Are we still on for 11?', findRichText: true),
      findsOneWidget,
    );
    await _tap(tester, _word('Clear all'));
    expect(surfaceCleared, ['group:Messages']);
    // Rows have no word of their own.
    expect(
      find.descendant(
        of: find.byType(MobileNotificationAppGroup),
        matching: _word('Clear'),
      ),
      findsNothing,
    );
    await settleSurface(tester);
  });

  testWidgets('Denial\'s stacked group, opened, clears in one tap', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      _scene('history-grouped'),
      surfacePortrait,
      _stackedWords,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MobileNotificationCard).first),
    );
    container
        .read(expandedNotificationGroupsProvider.notifier)
        .expand('Messages');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byIcon(Icons.expand_less_rounded), findsOneWidget);
    await _tap(tester, _word('Clear all'));
    expect(surfaceCleared, ['group:Messages']);
    await settleSurface(tester);
  });

  testWidgets('a banner\'s "Hide" hides it and leaves it in the list', (
    tester,
  ) async {
    await pumpSurface(tester, bannerOfScene, surfacePortrait, wordsTokens);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    final hide = _word('Hide');
    expect(hide, findsOneWidget);
    expect(
      tester.getSemantics(hide),
      matchesSemantics(
        label: 'Hide',
        hint: 'Hide notification, keep it in the list',
        isButton: true,
        hasTapAction: true,
      ),
    );
    // Hidden, the banner is gone, and its word with it.
    final container = ProviderScope.containerOf(tester.element(hide));
    await _tap(tester, hide);
    expect(surfaceCleared, ['hide:4']);
    expect(hide, findsNothing);
    final state = container.read(desktopNotificationsProvider);
    expect(
      state.history.map((record) => record.notification.id),
      contains(4),
      reason: 'still in the shade and on the lock',
    );
    expect(
      state.groups.map((group) => group.newest.notification.id),
      contains(4),
    );
    await settleSurface(tester);
  });

  testWidgets('Denial keeps its cards and banner without words', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      _scene('history-grouped'),
      surfacePortrait,
      ShellDesignTokens.denial,
    );
    expect(find.byType(ShellClosingWord), findsNothing);
    await settleSurface(tester);
    await pumpSurface(
      tester,
      bannerOfScene,
      surfacePortrait,
      ShellDesignTokens.denial,
    );
    expect(find.byType(ShellClosingWord), findsNothing);
    await settleSurface(tester);
  });

  final long = historyOfScene('history-long', [
    surfaceNote(
      21,
      'Messages',
      'Laure',
      'Running ten minutes late, start without me',
      actions: [
        'Reply to everyone in the thread',
        'Mark the conversation as read',
      ],
    ),
  ]);
  for (final (side, size) in [
    ('upright', surfacePortrait),
    ('turned', surfaceLandscape),
  ]) {
    for (final (language, locale) in [
      ('en', const Locale('en')),
      ('zh', const Locale('zh')),
    ]) {
      testWidgets('$side, $language, 1.3x: long actions and the word wrap', (
        tester,
      ) async {
        await pumpSurface(
          tester,
          long,
          size,
          wordsTokens,
          textScale: 1.3,
          locale: locale,
        );
        expect(tester.takeException(), isNull, reason: 'no overflow');
        final word = find.byType(ShellClosingWord);
        expect(word, findsOneWidget);
        final card = tester.getRect(find.byType(MobileNotificationCard));
        final rect = tester.getRect(word);
        expect(
          card.contains(rect.topLeft) && card.contains(rect.bottomRight),
          isTrue,
          reason: 'the word is inside its card',
        );
        expect(rect.height, greaterThanOrEqualTo(44), reason: 'touch height');
        await settleSurface(tester);
      });
    }
  }

  testWidgets('a dialog says "Done" where its cross was', (tester) async {
    var closed = 0;
    for (final (tokens, word) in [
      (ShellDesignTokens.denial, false),
      (wordsTokens, true),
    ]) {
      await pumpSurface(
        tester,
        (
          name: 'close',
          overrides: () => const [],
          build: (size, props) => Center(
            child: ShellCloseControl(
              label: 'Close power and session controls',
              onPressed: () => closed++,
              mark: const Icon(Icons.close_rounded),
            ),
          ),
          then: null,
        ),
        surfacePortrait,
        tokens,
      );
      expect(
        find.byIcon(Icons.close_rounded),
        word ? findsNothing : findsOneWidget,
      );
      if (word) {
        expect(find.text('Done'), findsOneWidget);
        await _tap(tester, find.text('Done'));
        expect(closed, 1);
        final semantics = tester.getSemantics(find.byType(ShellClosingWord));
        expect(semantics.hint, 'Close power and session controls');
      }
      await settleSurface(tester);
    }
  });
}

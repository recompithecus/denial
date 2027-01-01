// Per-app groups (ShellNotificationGrouping.appGroup): the row limits in
// the shade and on the lock screen, the line that counts the rest, and a
// group of one drawn as a card with no head.
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/surface_scenes.dart';

const _grouped = ShellDesignTokens(
  id: 'grouped-test',
  notifications: ShellNotificationTokens(
    grouping: ShellNotificationGrouping.appGroup,
    meta: ShellNotificationMeta.afterBody,
    actionStyle: ShellNotificationActionStyle.words,
    actionsAlwaysShown: true,
    dismissButton: true,
    groupRows: 3,
    lockGroupRows: 1,
    // The test font is wide: room for every body in full.
    bodyMaxLines: 8,
  ),
);

SurfaceScene _scene(String name) =>
    notificationGroupScenes.firstWhere((scene) => scene.name == name);

Finder _words(String text) => find.text(text, findRichText: true);

const _rows = [
  'Running ten minutes late, start without me',
  'Table by the window, the one with the plant',
  'Ordered you a flat white',
  'Are we still on for 11?',
];

void main() {
  test('a group shows at most its limit and counts the rest', () {
    expect(MobileNotificationAppGroup.rowsFor(4, 3), (rows: 3, more: 1));
    expect(MobileNotificationAppGroup.rowsFor(4, 1), (rows: 1, more: 3));
    expect(MobileNotificationAppGroup.rowsFor(3, 3), (rows: 3, more: 0));
    expect(MobileNotificationAppGroup.rowsFor(4, null), (rows: 4, more: 0));
  });

  testWidgets('the shade shows the newest three and "1 more"', (tester) async {
    await pumpSurface(
      tester,
      _scene('history-grouped'),
      surfacePortrait,
      _grouped,
    );
    expect(find.byType(MobileNotificationAppGroup), findsOneWidget);
    for (final row in _rows.take(3)) {
      expect(_words(row), findsOneWidget, reason: row);
    }
    expect(_words(_rows[3]), findsNothing);
    expect(_words('1 more from Messages'), findsOneWidget);
    // The two apps that sent one each are cards, with no head.
    expect(find.byType(MobileNotificationCard), findsNWidgets(2));

    // The line opens the group in place.
    await tester.tap(_words('1 more from Messages'));
    await tester.pump(const Duration(milliseconds: 600));
    for (final row in _rows) {
      expect(_words(row), findsOneWidget, reason: row);
    }
    expect(_words('1 more from Messages'), findsNothing);
    await settleSurface(tester);
  });

  for (final (side, size) in [
    ('upright', surfacePortrait),
    ('turned', surfaceLandscape),
  ]) {
    testWidgets('the lock shows the newest one and "3 more", $side', (
      tester,
    ) async {
      await pumpSurface(tester, _scene('lock-grouped'), size, _grouped);
      expect(find.byType(MobileNotificationAppGroup), findsOneWidget);
      expect(_words(_rows[0]), findsOneWidget);
      for (final row in _rows.skip(1)) {
        expect(_words(row), findsNothing, reason: row);
      }
      expect(_words('3 more from Messages'), findsOneWidget);
      // Locked, a row has no actions.
      expect(_words('Reply'), findsNothing);
      await settleSurface(tester);
    });
  }

  testWidgets('Denial keeps its stacked card', (tester) async {
    await pumpSurface(
      tester,
      _scene('history-grouped'),
      surfacePortrait,
      ShellDesignTokens.denial,
    );
    expect(find.byType(MobileNotificationAppGroup), findsNothing);
    expect(find.byType(MobileNotificationCard), findsNWidgets(3));
    await settleSurface(tester);
  });
}

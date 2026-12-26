// The words-lead card against its spec (NOTES-B-GROUPED.md): its corners
// are the theme's notification radius on screen in the shade, on the lock
// and on the banner; the details chevron sits on the action words' line; a
// word alone on its line starts where the text above starts; the focus ring
// is drawn over an opaque card. Denial keeps its corners.
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/shell_closing.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'notification_closing_test.dart' show wordsTokens;
import 'support/surface_scenes.dart';

/// Words, opaque tiers, and the theme's notification radius: 21 at the
/// scenes' roundness 1.2 is 25.2 on screen.
final _spec = ShellDesignTokens(
  id: 'spec-test',
  radii: const ShellRadiusScale(notification: 21),
  states: const ShellStateStyle(opaqueTiers: true),
  notifications: const ShellNotificationTokens(
    grouping: ShellNotificationGrouping.appGroup,
    meta: ShellNotificationMeta.afterBody,
    actionStyle: ShellNotificationActionStyle.words,
    actionsAlwaysShown: true,
    actionHeight: 44,
    actionMinimumWidth: 44,
    actionHorizontalInset: 0,
    actionSpacing: 22,
    bodyMaxLines: 8,
    themeCorners: true,
  ),
  closing: wordsTokens.closing,
  lock: const ShellLockTokens(notesGroups: null),
);

final _opening = [
  surfaceNote(
    31,
    'Messages',
    'Laure',
    'Dinner at 7?',
    opens: true,
    actions: ['Reply'],
  ),
  surfaceNote(
    32,
    'Terminal',
    'Build finished',
    'All tests passed.',
    opens: true,
    minutesAgo: 2,
  ),
];

/// The on-screen corner radius of every card's surface in the scene.
List<double> _corners(WidgetTester tester) {
  final radii = <double>[];
  final boxes = find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        widget.decoration is BoxDecoration &&
        (widget.decoration as BoxDecoration).borderRadius != null &&
        ((widget.decoration as BoxDecoration).gradient != null ||
            (widget.decoration as BoxDecoration).color != null),
  );
  for (final element
      in find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is MobileNotificationCard ||
                  widget is MobileNotificationAppGroup,
            ),
            matching: boxes,
          )
          .evaluate()) {
    final box = element.renderObject! as RenderBox;
    final decoration =
        (element.widget as DecoratedBox).decoration as BoxDecoration;
    final scale =
        tester.getRect(find.byElementPredicate((e) => e == element)).width /
        box.size.width;
    final radius = decoration.borderRadius!.resolve(TextDirection.ltr);
    radii.add(radius.topLeft.x * scale);
  }
  return radii;
}

void main() {
  for (final (place, scene) in [
    ('shade', historyOfScene('history-opening', _opening)),
    ('lock', lockOfScene('lock-opening', _opening)),
    ('banner', bannerOfScene),
    for (final scene in notificationGroupScenes) (scene.name, scene),
  ]) {
    testWidgets('$place: corners are the notification radius on screen', (
      tester,
    ) async {
      await pumpSurface(tester, scene, surfacePortrait, _spec);
      final radii = _corners(tester);
      expect(radii, isNotEmpty);
      // On the lock a card that leaves the list gets smaller, corners and all.
      final (still, leaving) = place.startsWith('lock')
          ? (radii.where((radius) => radius > 25), radii)
          : (radii, const <double>[]);
      expect(still, isNotEmpty);
      for (final radius in still) {
        expect(radius, closeTo(25.2, 0.05));
      }
      for (final radius in leaving) {
        expect(radius, lessThan(25.25));
      }
      await settleSurface(tester);
    });
  }

  testWidgets('Denial keeps its corners', (tester) async {
    await pumpSurface(
      tester,
      historyOfScene('history-opening', _opening),
      surfacePortrait,
      ShellDesignTokens.denial,
    );
    for (final radius in _corners(tester)) {
      expect(radius, isNot(closeTo(25.2, 0.05)));
    }
    await settleSurface(tester);
  });

  testWidgets('the chevron sits on the action words\' line', (tester) async {
    await pumpSurface(
      tester,
      historyOfScene('history-opening', _opening),
      surfacePortrait,
      _spec,
    );
    for (final (index, word) in [(0, 'Reply'), (1, 'Clear')]) {
      final card = find.byType(MobileNotificationCard).at(index);
      final chevron = find.descendant(
        of: card,
        matching: find.byIcon(Icons.expand_more_rounded),
      );
      final line = find.descendant(of: card, matching: find.text(word)).first;
      expect(
        tester.getCenter(chevron).dy,
        closeTo(tester.getCenter(line).dy, 0.5),
        reason: word,
      );
    }
    await settleSurface(tester);
  });

  testWidgets('a word alone on its line starts with the text above', (
    tester,
  ) async {
    for (final (scene, word) in [
      (historyOfScene('history-opening', _opening), 'Clear'),
      (bannerOfScene, 'Hide'),
    ]) {
      await pumpSurface(tester, scene, surfacePortrait, _spec);
      final card = find.byType(MobileNotificationCard).last;
      final text = find.descendant(
        of: find.descendant(of: card, matching: find.byType(ShellClosingWord)),
        matching: find.text(word),
      );
      final title = find
          .descendant(of: card, matching: find.byType(RichText))
          .first;
      expect(
        tester.getTopLeft(text).dx,
        closeTo(tester.getTopLeft(title).dx, 0.5),
        reason: word,
      );
      expect(
        tester.getSize(find.byType(ShellClosingWord).last).height,
        greaterThanOrEqualTo(44),
      );
      await settleSurface(tester);
    }
  });

  testWidgets('the focus ring is drawn over an opaque card', (tester) async {
    await pumpSurface(
      tester,
      historyOfScene('history-opening', _opening),
      surfacePortrait,
      _spec,
    );
    final ring = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(MobileNotificationCard).first,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is DecoratedBox &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).gradient == null &&
                  (widget.decoration as BoxDecoration).color == null &&
                  (widget.decoration as BoxDecoration).borderRadius != null,
            ),
          )
          .first,
    );
    expect(ring.position, DecorationPosition.foreground);
    await settleSurface(tester);
  });
}

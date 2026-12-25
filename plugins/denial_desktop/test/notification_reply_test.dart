// The reply field on a card: what he typed goes whole to the notification it
// was typed on, once, and is kept until the app has it.
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/surface_scenes.dart';

/// The actions stand on every card, and are words.
const _cards = ShellDesignTokens(
  id: 'reply-test',
  notifications: ShellNotificationTokens(
    actionStyle: ShellNotificationActionStyle.words,
    actionsAlwaysShown: true,
  ),
);

/// The same, with the accent only on what is on and no lines in flow.
const _neutral = ShellDesignTokens(
  id: 'reply-neutral',
  states: ShellStateStyle(accentFills: false, inFlowOutlines: false),
  notifications: ShellNotificationTokens(
    actionStyle: ShellNotificationActionStyle.words,
    actionsAlwaysShown: true,
  ),
);

/// Its cards have the theme's own corners: 21 at the scenes' roundness 1.2 is
/// 25.2 on the screen.
const _cornered = ShellDesignTokens(
  id: 'reply-corners',
  radii: ShellRadiusScale(notification: 21),
  notifications: ShellNotificationTokens(
    grouping: ShellNotificationGrouping.appGroup,
    actionStyle: ShellNotificationActionStyle.words,
    actionsAlwaysShown: true,
    themeCorners: true,
  ),
);

/// The corners on the screen of every surface as wide as a card: not the
/// field's, nor a button's.
List<double> _cardCorners(WidgetTester tester) {
  final corners = <double>[];
  final boxes = find.descendant(
    of: find.byWidgetPredicate(
      (widget) =>
          widget is MobileNotificationCard ||
          widget is MobileNotificationAppGroup,
    ),
    matching: find.byType(DecoratedBox),
  );
  for (final element in boxes.evaluate()) {
    final decoration = (element.widget as DecoratedBox).decoration;
    if (decoration is! BoxDecoration) continue;
    final radius = decoration.borderRadius?.resolve(TextDirection.ltr);
    final box = element.renderObject! as RenderBox;
    final shown = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    if (radius == null || shown.width < surfacePortrait.width * 0.8) continue;
    corners.add(radius.topLeft.x * shown.width / box.size.width);
  }
  return corners;
}

final _field = find.byType(EditableText);
final _laure = surfaceChatNote(1, 'Laure', 'Dinner at 7?');
final _omar = surfaceChatNote(2, 'Omar', 'Are you home?');

Finder _words(String text) => find.text(text, findRichText: true);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// The shell's banner with Laure's chat on it.
Future<void> _banner(WidgetTester tester) async {
  await pumpSurface(
    tester,
    bannerLayer,
    surfacePortrait,
    _cards,
  );
  await surfaceShows(tester, _laure);
}

Future<void> _type(WidgetTester tester, String text) async {
  await _tap(tester, _words('Reply'));
  await tester.enterText(_field, text);
  await tester.pump();
}

String _typed(WidgetTester tester) =>
    tester.widget<EditableText>(_field).controller.text;

void main() {
  setUp(() {
    surfaceCleared.clear();
    surfaceReplies.clear();
    surfaceTakesReplies = true;
  });

  testWidgets('the words go once, to the card they were typed on', (
    tester,
  ) async {
    await _banner(tester);
    await _type(tester, 'Yes, see you there');

    // Another chat writes, and the banner has had its time.
    await surfaceShows(tester, _omar);
    await tester.pump(const Duration(seconds: 30));
    expect(_words('Dinner at 7?'), findsOneWidget);
    expect(_words('Are you home?'), findsNothing);

    // Two presses on "Send" before the next frame.
    await tester.tap(_words('Send'));
    await tester.tap(_words('Send'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 600));
    expect(surfaceReplies, [(1, 'Yes, see you there')]);
    expect(surfaceCleared, isEmpty);

    // Now the other chat has its turn, and its field is empty.
    expect(_words('Are you home?'), findsOneWidget);
    await _tap(tester, _words('Reply'));
    expect(_typed(tester), isEmpty);
    await settleSurface(tester);
  });

  testWidgets('a banner has its time once the field is closed', (tester) async {
    await _banner(tester);
    await _type(tester, 'Yes');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_field, findsNothing);
    expect(surfaceCleared, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    expect(surfaceCleared, ['hide:1']);
    await settleSurface(tester);
  });

  testWidgets('words that the app has not taken come back', (tester) async {
    await _banner(tester);
    // Deniald cannot be reached: the field stays as it is.
    surfaceTakesReplies = false;
    await _type(tester, 'Yes');
    await _tap(tester, _words('Send'));
    expect(_typed(tester), 'Yes');

    // Sent, but the app was not there, or died with it: it stands as before.
    surfaceTakesReplies = true;
    await _tap(tester, _words('Send'));
    expect(_field, findsNothing);
    await surfaceShows(
      tester,
      surfaceChatNote(1, 'Laure', 'Or at 8?', alert: false),
    );
    await _tap(tester, _words('Reply'));
    expect(_typed(tester), 'Yes');

    // Taken: the next answer starts empty.
    await _tap(tester, _words('Send'));
    await surfaceShows(
      tester,
      surfaceChatNote(1, 'Laure', 'Or at 8?', alert: false, answered: 1),
    );
    await _tap(tester, _words('Reply'));
    expect(_typed(tester), isEmpty);
    expect(surfaceReplies, [(1, 'Yes'), (1, 'Yes')]);
    await settleSurface(tester);
  });

  testWidgets('a number that comes again does not get older words', (
    tester,
  ) async {
    await _banner(tester);
    await _type(tester, 'Yes');
    await surfaceCloses(tester, 1);
    expect(_field, findsNothing);
    // Deniald has started again and counts from 1.
    await surfaceShows(tester, surfaceChatNote(1, 'Omar', 'Are you home?'));
    await _tap(tester, _words('Reply'));
    expect(_typed(tester), isEmpty);
    await settleSurface(tester);
  });

  testWidgets('keys and taps in the field never open or clear the card', (
    tester,
  ) async {
    await _banner(tester);
    await _type(tester, 'Yes');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.tap(_field);
    await tester.drag(_field, const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(surfaceCleared, isEmpty);
    expect(_field, findsOneWidget);
    // The keyboard's own "send".
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump(const Duration(milliseconds: 300));
    expect(surfaceReplies, [(1, 'Yes')]);
    expect(surfaceCleared, isEmpty);
    await settleSurface(tester);
  });

  testWidgets('what is too long is not cut, and blanks are not sent', (
    tester,
  ) async {
    await _banner(tester);
    final whole = 'é' * 2048;
    await _type(tester, whole);
    await tester.enterText(_field, '$whole!');
    expect(_typed(tester), whole);
    await settleSurface(tester);
  });

  testWidgets('the lock closes the field and shows none', (tester) async {
    await _banner(tester);
    await _type(tester, 'A secret');
    await surfaceLocks(tester);
    expect(_field, findsNothing);
    expect(_words('A secret'), findsNothing);
    expect(_words('Reply'), findsNothing);
    await settleSurface(tester);
  });

  testWidgets('a card in the shade keeps its words while others arrive', (
    tester,
  ) async {
    await pumpSurface(
      tester,
      historyOfScene('history-reply', [_laure, _omar]),
      surfacePortrait,
      _cards,
    );
    await _tap(tester, _words('Reply').first);
    await tester.enterText(_field, 'Yes');
    await surfaceShows(tester, surfaceChatNote(3, 'Ines', 'Look at this'));
    expect(_typed(tester), 'Yes');
    await _tap(tester, _words('Send'));
    expect(surfaceReplies, [(1, 'Yes')]);
    await settleSurface(tester);
  });

  testWidgets('the last card in the shade stands above the keyboard', (
    tester,
  ) async {
    final people = ['Laure', 'Omar', 'Ines', 'Noor', 'Emil', 'Ada', 'Sven'];
    await pumpSurface(
      tester,
      historyOfScene('history-keyboard', [
        for (final (index, name) in people.indexed)
          surfaceChatNote(index + 1, name, 'Are you home?'),
      ]),
      surfacePortrait,
      _cards,
    );
    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 600));
    await _tap(tester, _words('Reply').last);
    await tester.enterText(_field, 'Yes');
    final bottom = surfacePortrait.height;
    // It comes up over some frames, and the field goes with it.
    for (final extent in [100.0, 300.0, 420.0]) {
      await surfaceKeyboard(tester, extent);
      expect(tester.getRect(_field).bottom, lessThanOrEqualTo(bottom - extent));
    }
    expect(_typed(tester), 'Yes');
    // Without the field the list has no empty room at its end.
    await _tap(tester, _words('Send'));
    expect(_field, findsNothing);
    expect(tester.getRect(_words('Reply').last).bottom, greaterThan(bottom - 420));
    await settleSurface(tester);
  });

  for (final (name, tokens, own) in [
    ('Denial\'s field is in its accent', ShellDesignTokens.denial, true),
    ('so is one in a theme that fills with it', _cards, true),
    (
      'a theme that keeps the accent for what is on has a neutral field',
      _neutral,
      false,
    ),
  ]) {
    testWidgets(name, (tester) async {
      await pumpSurface(
        tester,
        historyOfScene('reply-look', [_laure]),
        surfacePortrait,
        tokens,
      );
      final action = _words('Reply');
      if (action.evaluate().isEmpty) {
        await _tap(tester, _words('Dinner at 7?'));
      }
      await _tap(tester, _words('Reply'));
      final theme = ShellTheme.of(tester.element(_field));
      final editor = tester.widget<EditableText>(_field);
      final box = tester
          .widgetList<Container>(
            find.ancestor(of: _field, matching: find.byType(Container)),
          )
          .map((container) => container.decoration)
          .whereType<BoxDecoration>()
          .first;
      final line = (box.border! as Border).top;
      expect(line.style, BorderStyle.solid);
      expect(line.width, 1);
      if (own) {
        expect(line.color, theme.accent);
        expect(editor.cursorColor, theme.accent);
        expect(editor.selectionColor, theme.accentPalette.container);
      } else {
        expect(line.color, theme.colors.textSecondary);
        expect(editor.cursorColor, theme.colors.panelText);
      }
      await settleSurface(tester);
    });
  }

  for (final (place, scene) in [
    ('a banner', bannerLayer),
    ('a single card', historyOfScene('reply-single', [_laure])),
    (
      'a group',
      historyOfScene('reply-group', [
        _laure,
        surfaceChatNote(2, 'Laure', 'Or at 8?'),
      ]),
    ),
  ]) {
    testWidgets('$place keeps its corners with the field open', (tester) async {
      await pumpSurface(tester, scene, surfacePortrait, _cornered);
      if (place == 'a banner') await surfaceShows(tester, _laure);
      await _tap(tester, _words('Reply').first);
      expect(_field, findsOneWidget);
      final corners = _cardCorners(tester);
      expect(corners, isNotEmpty);
      expect(corners, everyElement(closeTo(25.2, 0.05)));
      await settleSurface(tester);
    });
  }
}

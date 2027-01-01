// The lock screen's notifications and the swipe that opens the PIN: a drag
// that starts on the list scrolls it while it has more cards to show that
// way; any other drag opens the PIN, as before.
import 'package:denial_desktop/src/state/osk_shape.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A small phone upright, so three cards overflow; asama turned.
const _upright = Size(412, 839);
const _turned = Size(1195, 540);
final _now = DateTime(2026, 12, 20, 9, 41);

class _Shell extends ReferenceShellController {
  @override
  ReferenceShellState build() => ReferenceShellState.initial(
    ShellState(windows: const [], windowSnapshotSequence: 0, locked: false),
  );
}

class _Auth extends AuthenticationController {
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
      pinLength: 6,
    );
  }
}

/// The groups a swipe aside asked to clear.
final _dismissed = <String>[];

class _Notes extends DesktopNotificationsController {
  _Notes(this.notes);
  final List<DesktopNotification> notes;
  @override
  bool dismissGroupFromHistory(String groupKey) {
    _dismissed.add(groupKey);
    return true;
  }

  @override
  DesktopNotificationsState build() => DesktopNotificationsState(
    active: {for (final note in notes) note.id: note},
    history: [
      for (final (index, note) in notes.indexed)
        DesktopNotificationRecord(
          notification: note,
          sequence: notes.length - index,
          unread: false,
        ),
    ],
  );
}

DesktopNotification _note(int id, String app, String summary, String body) =>
    DesktopNotification(
      id: id,
      sender: app,
      appName: app,
      appIcon: '',
      summary: summary,
      body: body,
      actions: const [],
      urgency: DesktopNotificationUrgency.normal,
      category: '',
      desktopEntry: '',
      imagePath: '',
      imageData: null,
      resident: false,
      transient: false,
      suppressSound: false,
      actionIcons: false,
      soundName: '',
      soundFile: '',
      x: 0,
      y: 0,
      hasPosition: false,
      progress: 0,
      hasProgress: false,
      expireTimeoutMs: 0,
      timeMs: _now.millisecondsSinceEpoch,
    );

final _three = [
  _note(1, 'Messages', 'Laure', 'Running ten minutes late, start without me'),
  _note(2, 'Terminal', 'Build finished', 'All 3,412 tests passed, 0 failed.'),
  _note(3, 'Mail', 'Your order has shipped', 'Arriving Tuesday.'),
];

/// The lock screen at [size] with [notes].
Future<void> _pump(
  WidgetTester tester,
  Size size,
  List<DesktopNotification> notes,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final theme = ShellThemeData(
    colors: ShellColorScheme.dark,
    accent: const Color(0xffd0bcff),
    transparencyMode: ShellTransparencyMode.off,
  );
  // These drags come as events, without the packets a changed touch is known by
  // (TouchOrigins): so they are not changed here.
  GestureBinding.instance.resamplingEnabled = false;
  addTearDown(() => GestureBinding.instance.resamplingEnabled = true);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        referenceShellProvider.overrideWith(_Shell.new),
        launcherSourcesProvider.overrideWithValue(const []),
        oskShapeProvider.overrideWithValue((split: false, height: 1.0)),
        effectiveShellPresentationProvider.overrideWithValue(
          ReferenceShellProfile.mobile,
        ),
        clockProvider.overrideWith((ref) => Stream.value(_now)),
        authenticationProvider.overrideWith(_Auth.new),
        desktopNotificationsProvider.overrideWith(() => _Notes(notes)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShellTheme(
          data: theme,
          child: MediaQuery(
            data: MediaQueryData(size: size, disableAnimations: true),
            child: const LockScreenLayer(
              unlockProgress: kAlwaysDismissedAnimation,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  // The shortcut buttons' app icon: this run has no assets.
  final missing = tester.takeException();
  expect('${missing ?? 'AssetManifest'}', contains('AssetManifest'));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 10));
}

Finder get _cards => find.byType(MobileNotificationCard);

ScrollPosition _list(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.ancestor(of: _cards.first, matching: find.byType(Scrollable)),
    )
    .position;

/// The PIN stage, a private widget of the lock screen.
bool _pinShown(WidgetTester tester) => find
    .byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_MobileLockPinStage',
    )
    .evaluate()
    .isNotEmpty;

/// A slow swipe up by [dy] from [from], so the face's release is a drag,
/// not a fling, unless it travels far.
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
  for (final (side, size) in [('upright', _upright), ('turned', _turned)]) {
    testWidgets('$side: a swipe up on an overflowing list scrolls to its '
        'last card, and the next one opens the PIN', (tester) async {
      await _pump(tester, size, _three);
      final list = _list(tester);
      expect(list.maxScrollExtent, greaterThan(0), reason: 'overflows');
      final last = tester.getRect(_cards.last);
      final viewport = tester.getRect(
        find.ancestor(of: _cards.first, matching: find.byType(Scrollable)),
      );
      // The cards leave in the last 24 px of the list's box.
      expect(last.bottom, greaterThan(viewport.bottom - 24), reason: 'cut');

      await _swipeUp(tester, tester.getCenter(_cards.first), 400);
      expect(_pinShown(tester), isFalse, reason: 'the list took the drag');
      expect(list.pixels, list.maxScrollExtent);
      expect(
        tester.getRect(_cards.last).bottom,
        lessThanOrEqualTo(viewport.bottom + 0.5),
        reason: 'the last card is in view',
      );

      // At its end the list has nothing more to show: the next swipe on it
      // opens the PIN.
      await _swipeUp(tester, tester.getCenter(_cards.last), 400);
      expect(_pinShown(tester), isTrue);
      await _settle(tester);
    });

    testWidgets('$side: a list that fits lets a swipe up on a card open the '
        'PIN', (tester) async {
      await _pump(tester, size, _three.take(1).toList());
      expect(_list(tester).maxScrollExtent, 0);
      await _swipeUp(tester, tester.getCenter(_cards.first), 400);
      expect(_pinShown(tester), isTrue);
      await _settle(tester);
    });

    testWidgets('$side: a swipe up that starts off the list opens the PIN', (
      tester,
    ) async {
      await _pump(tester, size, _three);
      expect(_list(tester).maxScrollExtent, greaterThan(0));
      await _swipeUp(
        tester,
        Offset(size.width * 0.25, size.height * 0.12),
        400,
      );
      expect(_pinShown(tester), isTrue);
      expect(_list(tester).pixels, 0);
      await _settle(tester);
    });

    testWidgets('$side: a card still swipes aside on an overflowing list', (
      tester,
    ) async {
      _dismissed.clear();
      await _pump(tester, size, _three);
      // Slowly, past half the card's width.
      final card = tester.getRect(_cards.first);
      final gesture = await tester.startGesture(
        card.centerLeft + const Offset(20, 0),
      );
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(Offset(card.width * 0.6 / 20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      // The card slides out, then asks to be cleared.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(_dismissed, hasLength(1));
      expect(_pinShown(tester), isFalse);
      expect(_list(tester).pixels, 0);
      await _settle(tester);
    });
  }
}

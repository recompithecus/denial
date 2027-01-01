import 'package:denial_flutter_sdk/input.dart' show TouchOrigins;

import 'dart:ui' as ui;
import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/gestures.dart'
    show
        PointerDownEvent,
        PointerAddedEvent,
        PointerRemovedEvent,
        PointerEvent,
        PointerDeviceKind;
import 'package:denial_flutter_sdk/platform.dart';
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

// A small phone upright, so three cards overflow; a larger one turned.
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

class _Notes extends DesktopNotificationsController {
  _Notes(this.notes);
  final List<DesktopNotification> notes;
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

/// The lock screen at [size] with [notes].
Future<void> _pump(
  WidgetTester tester,
  Size size,
  List<DesktopNotification> notes,
  _Bridge bridge,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final theme = ShellThemeData(
    colors: ShellColorScheme.dark,
    accent: const Color(0xffd0bcff),
    transparencyMode: ShellTransparencyMode.off,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        denialBridgeProvider.overrideWithValue(bridge),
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
            data: MediaQueryData(size: size, disableAnimations: false),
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

class _Bridge extends DenialBridge {
  final _ambient = StreamController<bool>.broadcast(sync: true);
  var _dark = false;

  void dark(bool dark) => _ambient.add(_dark = dark);

  @override
  Stream<bool> get ambientDisplay => _ambient.stream;
  @override
  bool get ambientDisplayActive => _dark;
  @override
  bool get ambientDisplayFingerprintOnly => false;
  @override
  void ambientDisplayReady() {}
}

const _frame = 1000000 ~/ 60;

/// The last finger: the engine gives each its own number.
var _finger = 0;

/// A 240 Hz finger crosses up to 512 pixels in 88 ms on a 60 Hz display.
Future<void> _move(
  WidgetTester tester,
  Offset at,
  Size size,
  double phase,
) async {
  final finger = ++_finger;
  final distance = min(512.0, size.height * 0.8);
  const frame = _frame;
  const hertz = 240;
  await tester.pump(Duration(microseconds: frame));
  // A frame is stamped with when it shows, a touch with when it was made.
  final start =
      SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds -
      frame;
  final off = (frame * phase).round();
  var last = at;
  ui.PointerData touch(ui.PointerChange change, int after, double up) {
    final to = at - Offset(0, up);
    final by = to - last;
    last = to;
    return ui.PointerData(
      viewId: tester.view.viewId,
      timeStamp: Duration(microseconds: start + off + after),
      change: change,
      device: 1,
      pointerIdentifier: finger,
      physicalX: to.dx,
      physicalY: to.dy,
      physicalDeltaX: by.dx,
      physicalDeltaY: by.dy,
      buttons: change == ui.PointerChange.up ? 0 : 1,
    );
  }

  const whole = 88000;
  final touches = <(int, ui.PointerData)>[
    (0, touch(ui.PointerChange.add, 0, 0)),
    (0, touch(ui.PointerChange.down, 0, 0)),
    for (var after = 1000000 ~/ hertz; after < whole; after += 1000000 ~/ hertz)
      (after, touch(ui.PointerChange.move, after, distance * after / whole)),
    (whole, touch(ui.PointerChange.move, whole, distance)),
    (whole + 1000, touch(ui.PointerChange.up, whole + 1000, distance)),
    (whole + 1000, touch(ui.PointerChange.remove, whole + 1000, distance)),
  ];
  var now = 0;
  while (touches.isNotEmpty) {
    now += frame;
    while (touches.isNotEmpty && touches.first.$1 + off + 1500 <= now) {
      ui.PlatformDispatcher.instance.onPointerDataPacket!(
        ui.PointerDataPacket(data: [touches.removeAt(0).$2]),
      );
    }
    await tester.pump(Duration(microseconds: frame));
  }
}

Offset _pill(WidgetTester tester) => tester.getCenter(
  find
      .descendant(
        of: find.byWidgetPredicate(
          (widget) => '${widget.runtimeType}' == '_LockSwipePill',
        ),
        matching: find.byType(CustomPaint),
      )
      .first,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Mirror the production packet hook while keeping the sampling offset fixed.
  final next = ui.PlatformDispatcher.instance.onPointerDataPacket!;
  ui.PlatformDispatcher.instance.onPointerDataPacket = (packet) {
    TouchOrigins.observePacket(packet);
    next(packet);
  };
  for (final size in [
    _upright,
    _turned,
    const Size(608, 1344),
    const Size(1344, 608),
  ]) {
    for (final phase in [0.0, 0.2, 0.4, 0.6, 0.8]) {
      for (final (origin, notes) in [('pill', 0), ('pill', 14), ('card', 14)]) {
        testWidgets('$size $phase $origin $notes', (tester) async {
          addTearDown(tester.view.display.reset);
          final gestures = GestureBinding.instance;
          // Off for a moment, the resampler forgets the last test's clock.
          gestures.resamplingEnabled = false;
          for (final event in const <PointerEvent>[
            PointerAddedEvent(kind: PointerDeviceKind.mouse, device: 77),
            PointerRemovedEvent(kind: PointerDeviceKind.mouse, device: 77),
          ]) {
            tester.binding.handlePointerEvent(event);
          }
          gestures.resamplingEnabled = true;
          tester.view.display.refreshRate = 1e6 / _frame;
          final bridge = _Bridge();

          await _pump(tester, size, [
            for (var i = 0; i < notes; i++)
              _note(i + 1, 'app$i', 'summary$i', 'body'),
          ], bridge);
          await tester.pump(const Duration(seconds: 1));
          bridge.dark(true);
          for (var at = 0; at < 1280000; at += _frame) {
            await tester.pump(Duration(microseconds: _frame));
          }
          // After its first touch the resampler goes by the screen's frames, no longer
          // by the wall clock. This one touches nothing.
          for (final change in [
            ui.PointerChange.add,
            ui.PointerChange.remove,
          ]) {
            ui.PlatformDispatcher.instance.onPointerDataPacket!(
              ui.PointerDataPacket(
                data: [
                  ui.PointerData(
                    viewId: tester.view.viewId,
                    timeStamp:
                        SchedulerBinding.instance.currentSystemFrameTimeStamp,
                    change: change,
                    device: 78,
                  ),
                ],
              ),
            );
            // It has to last for some frames.
            for (var i = 0; i < 4; i++) {
              await tester.pump(Duration(microseconds: _frame));
            }
          }
          bridge.dark(false);
          // As the shell sets it for such a panel (AdaptiveTouchSamplingOffset).
          gestures.samplingOffset = Duration(microseconds: -(_frame + 6000));

          expect(gestures.resamplingEnabled, isTrue);
          final list = notes == 0 ? null : _list(tester);
          if (notes > 0) expect(list!.extentAfter, greaterThan(1));
          final extent = list?.extentAfter ?? 0.0;
          final viewport = notes == 0
              ? Rect.zero
              : tester.getRect(
                  find.ancestor(
                    of: _cards.first,
                    matching: find.byType(Scrollable),
                  ),
                );
          final at = origin == 'pill'
              ? Offset(_pill(tester).dx, size.height - 12)
              : tester.getRect(_cards.first).intersect(viewport).center;
          var y = -1.0, peak = 0.0;
          void track() {
            peak = max(peak, list!.pixels.abs());
          }

          list?.addListener(track);
          void watch(PointerEvent event) {
            if (event is PointerDownEvent) y = event.position.dy;
          }

          gestures.pointerRouter.addGlobalRoute(watch);
          await _move(tester, at, size, phase);
          for (var i = 0; i < 90; i++) {
            await tester.pump(const Duration(milliseconds: 11));
          }
          gestures.pointerRouter.removeGlobalRoute(watch);
          list?.removeListener(track);
          final opened = _pinShown(tester);
          if (const bool.fromEnvironment('LOG_REPLAY')) {
            debugPrint(
              'ROW ${size.width.toInt()}x${size.height.toInt()},$phase,$origin,$notes,$extent,${at.dy},$y,$peak,$opened,${gestures.resamplingEnabled},${viewport.top},${viewport.bottom}',
            );
          }
          await _settle(tester);
          expect(y, greaterThan(0));
          expect(opened, origin == 'pill');
          expect(peak, origin == 'pill' ? equals(0) : greaterThan(0));
        });
      }
    }
  }
}

// While the screen is recorded, the top of a phone's screen always says so:
// Mix's island where it is on, else the pill in the clock's place, which
// stops the recording with one tap. Never neither.
import 'dart:async';

import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/shade/status_bar.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme_engine.dart';
import 'package:denial_mix/denial_mix.dart';
import 'package:denial_mix/src/island.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends ShellSettingsController {
  @override
  ShellSettings build() => const ShellSettings();
  void put(Map<String, Object> plugins) =>
      state = ShellSettings.fromJson({'plugins': plugins});
}

class _Recording extends ScreenRecordingController {
  var toggles = 0;
  @override
  ScreenRecordingState build() => const ScreenRecordingState(available: true);
  void run({required bool on}) => state = ScreenRecordingState(
    available: true,
    recording: on,
    startedAt: on ? DateTime.now() : null,
  );
  @override
  Future<void> toggle() async => toggles += 1;
}

class _Shell extends ReferenceShellController {
  _Shell({required this.locked});
  final bool locked;
  @override
  ReferenceShellState build() => ReferenceShellState.initial(
    ShellState(windows: const [], windowSnapshotSequence: 0, locked: locked),
  );
}

final _pill = find.byKey(const ValueKey('recording-pill'));

/// The island's mark: its red dot in the small pill.
final _island = find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey &&
      '${(widget.key! as ValueKey).value}'.contains('_Kind.recording'),
);

class _Phone {
  _Phone(this.settings, this.recording);
  final _Settings settings;
  final _Recording recording;
}

Future<_Phone> _pump(
  WidgetTester tester, {
  required bool island,
  bool locked = false,
  bool ongoing = true,
}) async {
  tester.view.physicalSize = const Size(540, 1195);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final settings = _Settings();
  final recording = _Recording();
  final container = ProviderContainer(
    overrides: [
      shellSettingsProvider.overrideWith(() => settings),
      screenRecordingProvider.overrideWith(() => recording),
      shellThemeEngineProvider.overrideWithValue(const Mix()),
      referenceShellProvider.overrideWith(() => _Shell(locked: locked)),
      clockProvider.overrideWith(
        (ref) => Stream.value(DateTime(2026, 12, 25, 9, 41)),
      ),
    ],
  );
  _container = container;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: ShellTheme(
        data: const ShellThemeData(),
        child: const DenialLocalizationScope(
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(540, 1195),
              padding: EdgeInsets.only(top: 32),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ShellDefaultTextStyle(
                child: Stack(
                  fit: StackFit.expand,
                  children: [ShadeStatusBar(), TopOverlayLayer()],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  settings.put({Island.on.id: island, if (!ongoing) Island.ongoing.id: false});
  // Past the island's own alignment, which a change of settings starts.
  await tester.pump(const Duration(seconds: 6));
  await tester.pump(const Duration(seconds: 1));
  return _Phone(settings, recording);
}

/// How much of the pill shows.
double _pillOpacity(WidgetTester tester) => _pill.evaluate().isEmpty
    ? 0
    : tester
          .widget<FadeTransition>(
            find
                .ancestor(of: _pill, matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;

/// Every frame of [time] shows one of the two marks.
Future<void> _alwaysMarked(WidgetTester tester, Duration time) async {
  const frame = Duration(milliseconds: 16);
  for (var at = Duration.zero; at < time; at += frame) {
    await tester.pump(frame);
    expect(
      _pillOpacity(tester) > 0.99 || _island.evaluate().isNotEmpty,
      isTrue,
      reason: 'no mark after $at',
    );
  }
}

late ProviderContainer _container;

/// Takes the phone away. The island gives its room back after its last frame,
/// so the providers outlive that frame, as they do in the shell.
Future<void> _settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  _container.dispose();
  await tester.pump(const Duration(minutes: 1));
}

void main() {
  testWidgets('island on: it shows the recording and the clock stays', (
    tester,
  ) async {
    final phone = await _pump(tester, island: true);
    expect(_island, findsNothing);
    phone.recording.run(on: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_island, findsWidgets);
    expect(_pill, findsNothing);
    phone.recording.run(on: false);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(_pill, findsNothing);
    await _settle(tester);
  });

  testWidgets('island off: the pill shows it, and one tap stops it', (
    tester,
  ) async {
    final phone = await _pump(tester, island: false);
    expect(_pill, findsNothing);
    phone.recording.run(on: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_pill, findsOneWidget);
    expect(_island, findsNothing);
    await tester.tap(_pill);
    expect(phone.recording.toggles, 1);
    await _settle(tester);
  });

  testWidgets('the island turned off and on while recording: never neither', (
    tester,
  ) async {
    final phone = await _pump(tester, island: true);
    phone.recording.run(on: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    phone.settings.put({Island.on.id: false});
    await _alwaysMarked(tester, const Duration(seconds: 1));
    expect(_pill, findsOneWidget);
    expect(_island, findsNothing);

    phone.settings.put({Island.on.id: true});
    await _alwaysMarked(tester, const Duration(seconds: 7));
    expect(_pill, findsNothing, reason: 'the island has taken over');
    expect(_island, findsWidgets);
    await _settle(tester);
  });

  testWidgets('locked, the island is covered and the pill shows it', (
    tester,
  ) async {
    final phone = await _pump(tester, island: true, locked: true);
    phone.recording.run(on: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_pill, findsOneWidget);
    await _settle(tester);
  });

  testWidgets("the island's own row off: neither, as the user chose", (
    tester,
  ) async {
    final phone = await _pump(tester, island: true, ongoing: false);
    phone.recording.run(on: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_pill, findsNothing);
    expect(_island, findsNothing);
    await _settle(tester);
  });
}

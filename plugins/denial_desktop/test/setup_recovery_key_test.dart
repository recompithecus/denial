// Setup shows the recovery key of an encrypted home once and never again. All
// of it can be read, at every size and text scale, and the button goes on in
// the key until its last digits have been on the screen. The key here is made up, and nothing is made,
// encrypted or started.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/features/setup/first_user_account.dart';
import 'package:denial_desktop/src/features/setup/first_user_setup_layer.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart'
    show PinKeypad;
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _key = '111111-222222-333333-444444-555555-666666-777777-888888';
final _groups = _key.split('-');

/// A helper that does nothing and says it did.
class _System extends FirstUserSystem {
  @override
  Future<bool> setZone(String helper, String zone) async => true;

  @override
  Future<FirstUserResult> make(String helper, FirstUserAccount account) async =>
      const FirstUserResult(FirstUserOutcome.made);

  @override
  Future<EncryptionResult> encrypt(
    String helper,
    String pin, {
    bool withoutTrustZone = false,
  }) async => const EncryptionResult(EncryptionOutcome.encrypted);

  @override
  Future<({String? key, String message})> recoveryKey(String helper) async =>
      (key: _key, message: '');

  @override
  Future<String?> start(String helper) => Completer<String?>().future;
}

/// No network, and no system bus to ask.
class _Offline extends NetworkConnectivityController {
  @override
  NetworkConnectivityState build() => NetworkConnectivityState.initial();
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Shows setup at [size], or gives it that size where it is up.
Future<void> _show(WidgetTester tester, Size size, double textScale) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  // The frost needs Denial's engine.
  const theme = ShellThemeData(transparencyMode: ShellTransparencyMode.off);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        firstUserHelperProvider.overrideWithValue('/helper'),
        firstUserSystemProvider.overrideWithValue(_System()),
        networkConnectivityProvider.overrideWith(_Offline.new),
        fingerprintDeviceProvider.overrideWith((ref) => Stream.value(false)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShellTheme(
          data: theme,
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              disableAnimations: true,
              textScaler: TextScaler.linear(textScale),
            ),
            child: DefaultTextStyle(
              style: theme.text.base.copyWith(fontFamily: 'Face'),
              child: const FirstUserSetupLayer(),
            ),
          ),
        ),
      ),
    ),
  );
  await _wait(tester);
}

Finder _button(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.button == true &&
      widget.properties.label == label,
);

Future<void> _press(WidgetTester tester, List<String> labels) async {
  final label = labels.firstWhere(
    (label) => _button(label).evaluate().isNotEmpty,
  );
  await tester.tap(_button(label));
  await _wait(tester);
}

/// Through every page before it, on a phone, and to the key on a screen of
/// [size].
Future<void> _toTheKey(WidgetTester tester, Size size, double textScale) async {
  await _show(tester, const Size(608, 1344), 1);
  for (var i = 0; i < 6 && find.text('Username').evaluate().isEmpty; i++) {
    await _press(tester, ['Next', 'Skip']);
  }
  await tester.enterText(find.byType(EditableText).first, 'Ada');
  await tester.pump();
  await _press(tester, ['Next']);
  await tester.enterText(find.byType(EditableText).at(0), 'half a word');
  await tester.enterText(find.byType(EditableText).at(1), 'half a word');
  await tester.pump();
  await _press(tester, ['Next']);
  // Typed, and typed again.
  for (var i = 0; i < 2 * FirstUserAccount.pinLength; i++) {
    tester.widget<PinKeypad>(find.byType(PinKeypad)).onDigit(1);
    await tester.pump();
  }
  await _wait(tester);
  await tester.enterText(find.byType(EditableText).first, 'Phone');
  await tester.pump();
  await _press(tester, ['Finish']);
  await _show(tester, size, textScale);
  // The page before has more words than the lowest screens have room for.
  while (tester.takeException() != null) {}
  await _press(tester, ['Create one']);
  expect(find.text(_groups.first), findsOneWidget);
}

/// How much of [box]'s height shows, from 0 to 1: the rest is cut by what is
/// round it.
double _share(RenderBox box, Size screen) {
  // No digit reaches the foot of its line.
  final at = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Rect.fromLTRB(0, 0, box.size.width, box.size.height - 4),
  );
  var left = Offset.zero & screen;
  RenderObject child = box;
  for (var parent = box.parent; parent != null; parent = parent.parent) {
    if (parent.describeApproximatePaintClip(child) case final clip?) {
      left = left.intersect(
        MatrixUtils.transformRect(parent.getTransformTo(null), clip),
      );
    }
    child = parent;
  }
  final shown = left.inflate(0.5).intersect(at);
  if (shown.width < at.width - 0.5) return 0;
  return (shown.height / at.height).clamp(0, 1).toDouble();
}

Set<String> _seen(Size screen) => {
  for (final group in _groups)
    for (final element in find.text(group).evaluate())
      if (_share(element.renderObject! as RenderBox, screen) == 1) group,
};

final _rest = _button('Show the rest');
final _done = _button('I wrote it down');

/// Whether the screen ends in a line of digits, which so looks cut, or above
/// them all.
bool _looksCut(Size screen) {
  final shares = [
    for (final group in _groups)
      _share(
        find.text(group).evaluate().single.renderObject! as RenderBox,
        screen,
      ),
  ];
  return shares.every((share) => share == 0) ||
      shares.any((share) => share > 0.2 && share < 0.9);
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 1));
}

void main() {
  setUpAll(() async {
    // A real face: the test font's squares are far wider than digits.
    final font = File(
      '../../packages/denial_flutter_sdk/assets/fonts/roboto_flex/'
      'RobotoFlex.ttf',
    );
    await ui.loadFontFromList(font.readAsBytesSync(), fontFamily: 'Face');
  });

  for (final size in const [
    Size(360, 600),
    Size(360, 640),
    Size(414, 736),
    Size(480, 800),
    Size(608, 1344),
    Size(1344, 608),
    Size(1024, 576),
    Size(600, 600),
    Size(720, 720),
    Size(960, 540),
    // Too low for all of it at once.
    Size(854, 480),
    Size(800, 480),
    Size(480, 480),
    Size(640, 360),
  ]) {
    for (final textScale in [1.0, 1.3, 2.0]) {
      testWidgets('the whole key can be read at '
          '${size.width.toInt()}x${size.height.toInt()}, text x$textScale', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        await _toTheKey(tester, size, textScale);

        var seen = _seen(size);
        final fits = seen.length == _groups.length;
        if (textScale == 1) expect(fits, size.height >= 540);
        expect(_rest, fits ? findsNothing : findsOneWidget);
        for (var i = 0; i < 20 && _rest.evaluate().isNotEmpty; i++) {
          expect(_done, findsNothing);
          expect(_looksCut(size), isTrue, reason: 'after $i');
          await tester.tap(_rest);
          await _wait(tester);
          seen = {...seen, ..._seen(size)};
        }
        expect(seen, _groups.toSet());
        expect(_done, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      });
    }
  }

  const low = Size(854, 480);

  testWidgets('a finger scrolls to the end of it too', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheKey(tester, low, 1);
    expect(_rest, findsOneWidget);
    await tester.drag(find.text('Recovery key'), const Offset(0, -400));
    await _wait(tester);
    expect(_seen(low), containsAll(_groups.sublist(6)));
    expect(_done, findsOneWidget);
    // Back at its start, what was read stays read.
    await tester.drag(find.text(_groups[7]), const Offset(0, 400));
    await _wait(tester);
    expect(_done, findsOneWidget);
    await _end(tester);
  });

  testWidgets('a second tap does not leave the page', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheKey(tester, low, 1);
    final at = tester.getCenter(_rest);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await _wait(tester);
    expect(find.text(_groups.last), findsOneWidget);
    // Then it does.
    await tester.tapAt(at);
    await _wait(tester);
    expect(find.text(_groups.last), findsNothing);
    await _end(tester);
  });

  testWidgets('the button works from a keyboard and a screen reader', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    await _toTheKey(tester, low, 1);
    expect(
      tester.getSemantics(_rest),
      isSemantics(
        label: 'Show the rest',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _wait(tester);
    expect(_seen(low), containsAll(_groups.sublist(6)));
    expect(
      tester.getSemantics(_done),
      isSemantics(
        label: 'I wrote it down',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    // The focus stayed on it.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _wait(tester);
    expect(find.text(_groups.last), findsNothing);
    semantics.dispose();
    await _end(tester);
  });
}

// Setup shows the recovery key of an encrypted home once and never again. All
// of it can be read, at every size and text scale, and the page is not left
// before each of its groups was on the screen, whichever way someone moves in
// it and whichever way the button is pressed. The key here is made up, and
// nothing is made, encrypted or started.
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
import 'package:material_ui/material_ui.dart' show Icons, MaterialApp;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderAnimatedOpacity;
import 'package:flutter/semantics.dart';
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

/// The groups that were whole on the screen in some frame.
final _seen = <String>{};

/// One frame. No frame offers to leave before all of the key was in one.
Future<void> _frame(WidgetTester tester, [int milliseconds = 16]) async {
  await tester.pump(Duration(milliseconds: milliseconds));
  _seen.addAll(_whole(tester));
  if (_done.evaluate().isNotEmpty) expect(_seen, _groups.toSet());
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await _frame(tester, 400);
  }
}

/// Shows setup at [size], or gives it that size where it is up.
Future<void> _show(
  WidgetTester tester,
  Size size,
  double textScale, {
  bool motion = false,
}) async {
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
              disableAnimations: !motion,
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

/// Through every page before it, on a phone, and to the offer of a key on a
/// screen of [size].
Future<void> _toTheOffer(
  WidgetTester tester,
  Size size,
  double textScale,
) async {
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
}

Future<void> _toTheKey(WidgetTester tester, Size size, double textScale) async {
  await _toTheOffer(tester, size, textScale);
  await _press(tester, ['Create one']);
  expect(find.text(_groups.first), findsOneWidget);
}

/// How much of each group's height is on the screen, from 0 to 1.
List<double> _shares(WidgetTester tester) => [
  for (final group in _groups)
    if (find.text(group).evaluate().firstOrNull case final element?)
      _share(element.renderObject! as RenderBox, tester.view.physicalSize)
    else
      0,
];

double _share(RenderBox box, Size screen) {
  // No digit reaches the foot of its line.
  final at = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Rect.fromLTRB(0, 0, box.size.width, box.size.height - 4),
  );
  var left = Offset.zero & screen;
  RenderObject child = box;
  for (var parent = box.parent; parent != null; parent = parent.parent) {
    if (parent is RenderAnimatedOpacity && parent.opacity.value < 1) return 0;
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

Set<String> _whole(WidgetTester tester) {
  final shares = _shares(tester);
  return {
    for (var i = 0; i < shares.length; i++)
      if (shares[i] == 1) _groups[i],
  };
}

final _rest = _button('Show the rest');
final _done = _button('I wrote it down');

/// Presses [button] as a screen reader does.
void _activate(WidgetTester tester, Finder button) {
  final node = tester.getSemantics(button);
  expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
  node.owner!.performAction(node.id, SemanticsAction.tap);
}

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.ancestor(
        of: find.text(_groups.last),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

Future<void> _wheel(WidgetTester tester, double by) =>
    tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byType(Scrollable).first),
        scrollDelta: Offset(0, by),
      ),
    );

/// Goes on with the button until it leaves the page.
Future<void> _readOn(
  WidgetTester tester, {
  FutureOr<void> Function(Finder button)? press,
}) async {
  press ??= (button) => _activate(tester, button);
  for (var i = 0; i < 30 && _rest.evaluate().isNotEmpty; i++) {
    await press(_rest);
    await _wait(tester);
  }
  // Not in the moment after its end came.
  await _wait(tester);
  await press(_done);
  await _wait(tester);
  expect(find.text(_groups.last), findsNothing);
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
  setUp(_seen.clear);

  const low = Size(854, 480);
  // Three screens long at twice the text, and no digits on the first.
  const long = Size(360, 600);

  void page(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        addTearDown(tester.view.reset);
        await body(tester);
        await _end(tester);
      });

  for (final size in const [
    long,
    Size(414, 736),
    Size(608, 1344),
    Size(1344, 608),
    Size(720, 720),
    Size(960, 540),
    // Too low for all of it at once.
    low,
    Size(800, 480),
    Size(480, 480),
    Size(640, 360),
  ]) {
    for (final textScale in [1.0, 1.3, 2.0]) {
      page('the whole key can be read at '
          '${size.width.toInt()}x${size.height.toInt()}, text x$textScale', (
        tester,
      ) async {
        await _toTheKey(tester, size, textScale);
        final fits = _whole(tester).length == _groups.length;
        if (textScale == 1) expect(fits, size.height >= 540);
        expect(_rest, fits ? findsNothing : findsOneWidget);
        await _readOn(
          tester,
          press: (button) async {
            // It ends in a line that looks cut, or above them all.
            final shares = _shares(tester);
            if (_rest.evaluate().isNotEmpty) {
              expect(
                shares.every((share) => share == 0) ||
                    shares.any((share) => share > 0.2 && share < 0.9),
                isTrue,
                reason: '$shares',
              );
            }
            await tester.tap(button);
          },
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  page('a finger scrolls to the end of it too', (tester) async {
    await _toTheKey(tester, low, 1);
    await tester.drag(find.text('Recovery key'), const Offset(0, -400));
    await _wait(tester);
    expect(_done, findsOneWidget);
    // Back at its start, what was read stays read.
    await tester.drag(find.text(_groups[7]), const Offset(0, 400));
    await _wait(tester);
    expect(_done, findsOneWidget);
  });

  page('a second tap does not leave the page', (tester) async {
    await _toTheKey(tester, low, 1);
    final at = tester.getCenter(_rest);
    await tester.tapAt(at);
    await _frame(tester, 50);
    await tester.tapAt(at);
    await _wait(tester);
    expect(find.text(_groups.last), findsOneWidget);
  });

  page('the button works from a keyboard and a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await _toTheKey(tester, long, 2);
    for (final (button, label) in [
      (_rest, 'Show the rest'),
      (_done, 'I wrote it down'),
    ]) {
      if (button == _done) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        for (var i = 0; i < 30 && _rest.evaluate().isNotEmpty; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await _wait(tester);
        }
      }
      expect(
        tester.getSemantics(button),
        isSemantics(
          label: label,
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
    }
    // The focus stayed on it.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _wait(tester);
    expect(find.text(_groups.last), findsNothing);
    semantics.dispose();
  });

  for (final motion in [false, true]) {
    page('its first frames say nothing wrong, motion $motion', (tester) async {
      await _toTheOffer(tester, low, 1);
      await _show(tester, const Size(960, 540), 1, motion: motion);
      await tester.tap(_button('Create one'));
      for (var i = 0; i < 40; i++) {
        await _frame(tester);
        expect(find.text('Show the rest'), findsNothing);
      }
      expect(_done, findsOneWidget);
    });
  }

  page('one frame of a larger screen counts, and none does not', (
    tester,
  ) async {
    await _toTheOffer(tester, const Size(608, 1344), 1);
    await tester.tap(_button('Create one'));
    await tester.idle();
    // The key is made, and the screen turns before a frame has shown it.
    await _show(tester, long, 2);
    expect(_seen, isEmpty);
    await _readOn(tester);
  });

  final steps = <String, Future<void> Function(WidgetTester tester)>{
    'a screen reader': (tester) async => _activate(tester, _rest),
    'Enter': (tester) => tester.sendKeyEvent(LogicalKeyboardKey.enter),
    'a wheel': (tester) => _wheel(tester, 390),
  };
  for (final MapEntry(key: way, value: step) in steps.entries) {
    page('two steps of $way in one frame pass over nothing', (tester) async {
      await _toTheKey(tester, long, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _frame(tester);
      await step(tester);
      await step(tester);
      await _wait(tester);
      await _readOn(tester);
    });
  }

  page('a jump to the end is not reading, and the arrow points back', (
    tester,
  ) async {
    await _toTheKey(tester, long, 2);
    Finder arrow(IconData icon) =>
        find.descendant(of: _rest, matching: find.byIcon(icon));
    expect(arrow(Icons.arrow_downward_rounded), findsOneWidget);
    await _wheel(tester, 2000);
    await _wait(tester);
    final position = _scroll(tester);
    expect(position.pixels, position.maxScrollExtent);
    expect(_seen, isNot(contains(_groups.first)));
    expect(arrow(Icons.arrow_upward_rounded), findsOneWidget);
    _activate(tester, _rest);
    await _wait(tester);
    expect(position.pixels, lessThan(position.maxScrollExtent));
    expect(_seen, contains(_groups.first));
    expect(arrow(Icons.arrow_downward_rounded), findsOneWidget);
    await _readOn(tester);
  });

  page('with motion too', (tester) async {
    await _toTheKey(tester, long, 2);
    await _show(tester, long, 2, motion: true);
    await _readOn(
      tester,
      press: (button) async {
        _activate(tester, button);
        for (var i = 0; i < 40; i++) {
          await _frame(tester);
        }
      },
    );
  });

  for (final (to, textScale) in const [
    (Size(600, 360), 2.0),
    (low, 1.0),
    (Size(640, 196), 2.0),
  ]) {
    page('turned to ${to.width.toInt()}x${to.height.toInt()} in the middle, '
        'text x$textScale', (tester) async {
      await _toTheKey(tester, long, 2);
      while (_seen.isEmpty) {
        _activate(tester, _rest);
        await _wait(tester);
      }
      expect(_seen, isNot(contains(_groups.last)));
      await _show(tester, to, textScale);
      await _readOn(tester);
      // The page after it needs more room than the lowest of these has.
      if (to.height < 200) tester.takeException();
    });
  }

  page('no room for the key keeps the page, and more room goes on', (
    tester,
  ) async {
    await _toTheKey(tester, long, 2);
    await _show(tester, const Size(640, 104), 2);
    for (var i = 0; i < 3; i++) {
      _activate(tester, _rest);
      await _wait(tester);
    }
    expect(_rest, findsOneWidget);
    await _show(tester, long, 2);
    await _readOn(tester);
  });

  page('a screen lower than a line still ends', (tester) async {
    await _toTheKey(tester, long, 2);
    await _show(tester, const Size(640, 150), 2);
    final position = _scroll(tester);
    // No group can be whole here: the list goes by without a gap.
    _seen.addAll(_groups);
    for (var i = 0; i < 40 && _rest.evaluate().isNotEmpty; i++) {
      final before = position.pixels;
      _activate(tester, _rest);
      await _wait(tester);
      expect(
        position.pixels - before,
        inExclusiveRange(0, position.viewportDimension + 0.5),
      );
    }
    expect(_done, findsOneWidget);
    expect(position.extentAfter, lessThan(24));
  });
}

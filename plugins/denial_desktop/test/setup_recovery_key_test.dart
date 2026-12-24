// Setup shows the recovery key of an encrypted home once and never again. All
// of it can be read, at every size and text scale, and the page is not left
// before each of its groups was on the screen, whichever way someone moves in
// it and whichever way the button is pressed. The key here is made up, and
// nothing is made, encrypted or started.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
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

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 400));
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

/// What shows of [box], from its own top: the rest is cut by what is round it.
/// No digit reaches the foot of its line, which does not count.
({double from, double to, double height}) _shown(RenderBox box, Size screen) {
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
  if (shown.width < at.width - 0.5 || shown.height <= 0) {
    return (from: 0, to: 0, height: at.height);
  }
  return (
    from: shown.top - at.top,
    to: shown.bottom - at.top,
    height: at.height,
  );
}

/// How much of [box]'s height shows, from 0 to 1.
double _share(RenderBox box, Size screen) {
  final (:from, :to, :height) = _shown(box, screen);
  return ((to - from) / height).clamp(0, 1).toDouble();
}

Set<String> _seen(Size screen) => {
  for (final group in _groups)
    for (final element in find.text(group).evaluate())
      if (_share(element.renderObject! as RenderBox, screen) == 1) group,
};

final _rest = _button('Show the rest');
final _done = _button('I wrote it down');

/// How much of each group shows.
List<double> _shares(Size screen) => [
  for (final group in _groups)
    _share(
      find.text(group).evaluate().single.renderObject! as RenderBox,
      screen,
    ),
];

/// Whether the screen ends in a line of digits, which so looks cut, or above
/// them all.
bool _looksCut(Size screen) {
  final shares = _shares(screen);
  return shares.every((share) => share == 0) ||
      shares.any((share) => share > 0.2 && share < 0.9);
}

/// Presses [button] as a screen reader does.
void _activate(WidgetTester tester, Finder button) {
  final node = tester.getSemantics(button);
  expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
  node.owner!.performAction(node.id, SemanticsAction.tap);
}

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .ancestor(
            of: find.text(_groups.last),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// Whether the page of the key was left.
bool get _left => find.text(_groups.last).evaluate().isEmpty;

/// Goes on with the button, by [press], until it leaves the page. Before that
/// every group was whole on the screen, those of [seen] earlier.
Future<void> _readOn(
  WidgetTester tester,
  Size size, {
  Set<String> seen = const {},
  FutureOr<void> Function(Finder button)? press,
  int frames = 0,
}) async {
  press ??= (button) => _activate(tester, button);
  final read = {...seen, ..._seen(size)};
  for (var i = 0; i < 24 && _rest.evaluate().isNotEmpty; i++) {
    expect(_done, findsNothing);
    await press(_rest);
    for (var frame = 0; frame < frames; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      read.addAll(_seen(size));
    }
    await _wait(tester);
    expect(_left, isFalse, reason: 'after $i');
    read.addAll(_seen(size));
  }
  expect(_done, findsOneWidget, reason: 'it ends');
  expect(read, _groups.toSet());
  await press(_done);
  await _wait(tester);
  expect(_left, isTrue);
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
          expect(_looksCut(size), isTrue, reason: 'after $i: ${_shares(size)}');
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

  // Three screens long, and nothing of the key on the first.
  const long = Size(360, 600);

  for (final (size, textScale) in const [
    (long, 2.0),
    (low, 1.0),
    (Size(960, 540), 1.0),
    (Size(608, 1344), 1.0),
  ]) {
    testWidgets('no frame at ${size.width.toInt()}x${size.height.toInt()} '
        'offers to go on too early', (tester) async {
      addTearDown(tester.view.reset);
      await _toTheOffer(tester, size, textScale);
      await tester.tap(_button('Create one'));
      final fits = size.height >= 540 && textScale == 1;
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        // Nor does the other label flash where all of the key shows.
        expect(fits ? _rest : _done, findsNothing, reason: 'frame $frame');
      }
      expect(fits ? _done : _rest, findsOneWidget);
      await _readOn(tester, size);
      await _end(tester);
    });
  }

  testWidgets('a press on the first frame does not leave', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheOffer(tester, long, 2);
    await tester.tap(_button('Create one'));
    await tester.pump();
    for (final button in [_rest, _done]) {
      if (button.evaluate().isNotEmpty) _activate(tester, button);
    }
    await _wait(tester);
    expect(_left, isFalse);
    await _end(tester);
  });

  for (final way in ['a wheel', 'a screen reader', 'a thrown finger']) {
    testWidgets('$way that jumps over groups has not read them', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _toTheKey(tester, long, 2);
      final position = _scroll(tester);
      final seen = _seen(long);
      switch (way) {
        case 'a wheel':
          await tester.sendEventToBinding(
            PointerScrollEvent(
              position: tester.getCenter(find.byType(Scrollable).first),
              scrollDelta: const Offset(0, 720),
            ),
          );
        case 'a screen reader':
          SemanticsNode? list;
          bool visit(SemanticsNode node) {
            if (node.getSemanticsData().hasAction(
              SemanticsAction.scrollToOffset,
            )) {
              list = node;
            }
            node.visitChildren(visit);
            return true;
          }

          final owner = tester.getSemantics(_rest).owner!;
          visit(owner.rootSemanticsNode!);
          owner.performAction(
            list!.id,
            SemanticsAction.scrollToOffset,
            Float64List.fromList([0, position.maxScrollExtent]),
          );
        case _:
          position.jumpTo(position.maxScrollExtent);
      }
      await _wait(tester);
      seen.addAll(_seen(long));
      expect(position.pixels, position.maxScrollExtent);
      expect(seen, isNot(contains(_groups.first)));
      expect(_rest, findsOneWidget);
      expect(_done, findsNothing);
      // The first press goes back to what was passed over.
      _activate(tester, _rest);
      await _wait(tester);
      expect(_seen(long), contains(_groups.first));
      await _readOn(tester, long, seen: seen);
      await _end(tester);
    });
  }

  testWidgets('the arrow points the way the button goes', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheKey(tester, long, 2);
    final position = _scroll(tester);
    bool points(IconData icon) => find
        .descendant(of: _rest, matching: find.byIcon(icon))
        .evaluate()
        .isNotEmpty;
    final ways = <bool>[];
    Future<void> press() async {
      final up = points(Icons.arrow_upward_rounded);
      expect(points(Icons.arrow_downward_rounded), !up);
      final before = position.pixels;
      _activate(tester, _rest);
      await _wait(tester);
      expect(position.pixels, up ? lessThan(before) : greaterThan(before));
      ways.add(up);
    }

    expect(points(Icons.arrow_downward_rounded), isTrue);
    // Past groups nobody has seen.
    position.jumpTo(position.maxScrollExtent);
    await _wait(tester);
    for (var i = 0; i < 24 && _rest.evaluate().isNotEmpty; i++) {
      await press();
    }
    expect(_done, findsOneWidget);
    // Back to them, and on from there.
    expect(ways.first, isTrue);
    expect(ways.last, isFalse);
    await _end(tester);
  });

  testWidgets('Tab and Enter read all of a long key', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheKey(tester, long, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await _readOn(
      tester,
      long,
      press: (_) => tester.sendKeyEvent(LogicalKeyboardKey.enter),
    );
    await _end(tester);
  });

  testWidgets('a screen reader reads all of a long key', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheKey(tester, long, 2);
    await _readOn(tester, long);
    await _end(tester);
  });

  testWidgets('with motion too', (tester) async {
    addTearDown(tester.view.reset);
    await _toTheKey(tester, long, 2);
    await _show(tester, long, 2, motion: true);
    await _readOn(tester, long, frames: 32);
    await _end(tester);
  });

  for (final (to, textScale) in const [
    (Size(600, 360), 2.0),
    (Size(640, 360), 1.3),
    (Size(854, 480), 1.0),
    // Too low for the page's own head: it gives way to a line of digits.
    (Size(640, 196), 2.0),
  ]) {
    testWidgets('turned to ${to.width.toInt()}x${to.height.toInt()} in the '
        'middle, text x$textScale', (tester) async {
      addTearDown(tester.view.reset);
      await _toTheKey(tester, long, 2);
      final seen = <String>{};
      // To its first lines, and no further.
      while (seen.isEmpty) {
        _activate(tester, _rest);
        await _wait(tester);
        seen.addAll(_seen(long));
      }
      expect(seen, isNot(contains(_groups.last)));
      await _show(tester, to, textScale);
      await _readOn(tester, to, seen: seen);
      // The page after it needs more room than the lowest of these has.
      if (to.height < 200) tester.takeException();
      await _end(tester);
    });
  }

  testWidgets('a screen lower than a line still ends', (tester) async {
    addTearDown(tester.view.reset);
    const flat = Size(640, 150);
    await _toTheKey(tester, long, 2);
    await _show(tester, flat, 2);
    // For one frame the page's head still takes its room.
    tester.takeException();
    // How far each group has passed over the screen without a gap.
    final through = {for (final group in _groups) group: 0.0};
    void look() {
      for (final group in _groups) {
        final box =
            find.text(group).evaluate().single.renderObject! as RenderBox;
        final (:from, :to, height: _) = _shown(box, flat);
        if (to > from && from <= through[group]! + 1) {
          through[group] = to > through[group]! ? to : through[group]!;
        }
      }
    }

    look();
    for (var i = 0; i < 40 && _rest.evaluate().isNotEmpty; i++) {
      final before = _scroll(tester).pixels;
      _activate(tester, _rest);
      await _wait(tester);
      look();
      if (_rest.evaluate().isNotEmpty) {
        expect(_scroll(tester).pixels, greaterThan(before));
      }
    }
    expect(_done, findsOneWidget);
    for (final group in _groups) {
      final box = find.text(group).evaluate().single.renderObject! as RenderBox;
      expect(
        through[group],
        greaterThanOrEqualTo(_shown(box, flat).height - 1),
        reason: group,
      );
    }
    await _end(tester);
  });
}

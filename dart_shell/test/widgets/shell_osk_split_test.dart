import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellOskClusterPreset;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Simon's phone, as Denial lays it out.
const _landscape = Size(896, 405);
const _portrait = Size(405, 896);

class _Keyboard {
  ShellOskClusterPreset preset = ShellOskClusterPreset.dpad;
  final keys = <ShellOskKeyIntent>[];
  final swipes = <ShellOskSwipe>[];
  var swipeKeys = 0;
}

/// A desktop screen, 2856 x 1592 pixels at 1.5.
const _desktop = Size(1904, 1061);

/// [view] is in logical pixels; the screen has [ratio] pixels to each.
Future<_Keyboard> _show(
  WidgetTester tester,
  Size view, {
  double ratio = 1,
}) async {
  tester.view.physicalSize = view * ratio;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  final keyboard = _Keyboard();
  final height = ReferenceShellMetrics.oskSheet(
    view,
    shortcuts: false,
    preset: keyboard.preset,
  ).height;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ShellTheme(
        data: const ShellThemeData(),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: height,
            child: StatefulBuilder(
              builder: (context, setState) => ShellOskPanel(
                layoutName: 'English (US)',
                onNextLayout: () {},
                clusterPreset: keyboard.preset,
                onClusterPreset: (preset) =>
                    setState(() => keyboard.preset = preset),
                onKey: keyboard.keys.add,
                onSwipe: keyboard.swipes.add,
                onSwipeKey: () => keyboard.swipeKeys++,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return keyboard;
}

/// The key named [label] for assistive technology.
Finder _labelled(Pattern label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.button == true &&
      switch (label) {
        String() => widget.properties.label == label,
        _ => label.allMatches(widget.properties.label ?? '').isNotEmpty,
      },
);

Finder _switch() => _labelled(RegExp(r', \d of 3$'));

Offset _key(WidgetTester tester, String label) =>
    tester.getCenter(_labelled(label).first);

void main() {
  testWidgets('a portrait sheet stays whole, with no cluster', (tester) async {
    await _show(tester, _portrait);
    expect(_switch(), findsNothing);
    expect(_labelled('q'), findsOneWidget);
  });

  testWidgets('the halves stand the edge inset in from the screen', (
    tester,
  ) async {
    for (final (view, ratio) in [(_landscape, 1.0), (_desktop, 1.5)]) {
      await _show(tester, view, ratio: ratio);
      // Q and P are the outer keys of the halves' top row.
      expect(tester.getRect(_labelled('q').first).left, closeTo(32, 0.01));
      expect(
        tester.getRect(_labelled('p').first).right,
        closeTo(view.width - 32, 0.01),
        reason: '$view at $ratio',
      );
    }
  });

  testWidgets('both halves type, and the cluster holds the arrows', (
    tester,
  ) async {
    final keyboard = await _show(tester, _landscape);
    expect(_switch(), findsOneWidget);
    await tester.tapAt(_key(tester, 'q'));
    await tester.tapAt(_key(tester, 'p'));
    await tester.tapAt(_key(tester, 'Up'));
    expect(
      [for (final key in keyboard.keys) key.text ?? key.key],
      ['q', 'p', 'Up'],
    );
  });

  testWidgets('a tap on the switch moves to the next preset', (tester) async {
    // A desktop's cluster has room for the whole number pad; on Simon's
    // landscape the edge inset leaves three columns, and it goes to the
    // shortcut row.
    final keyboard = await _show(tester, _desktop, ratio: 1.5);
    expect(_labelled('D-pad, 1 of 3'), findsOneWidget);
    await tester.tapAt(tester.getCenter(_switch()));
    await tester.pumpAndSettle();
    expect(keyboard.preset, ShellOskClusterPreset.numpad);
    expect(_labelled('Number pad, 2 of 3'), findsOneWidget);
    // The number pad's digits type like the number row's.
    await tester.tapAt(_key(tester, '7'));
    expect(keyboard.keys.last.text, '7');
  });

  testWidgets('holding the switch lists the presets; lifting picks one', (
    tester,
  ) async {
    final keyboard = await _show(tester, _landscape);
    final gesture = await tester.startGesture(tester.getCenter(_switch()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Editing'), findsOneWidget);
    await gesture.moveTo(tester.getCenter(find.text('Editing')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(keyboard.preset, ShellOskClusterPreset.editing);
    expect(find.text('Editing'), findsNothing);
  });

  testWidgets('a swipe across the gap reaches the decoder as unsplit', (
    tester,
  ) async {
    final keyboard = await _show(tester, _landscape);
    final from = _key(tester, 'e');
    final to = _key(tester, 'o');
    final gesture = await tester.startGesture(from);
    for (var step = 1; step <= 40; step++) {
      await gesture.moveTo(Offset.lerp(from, to, step / 40)!);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(keyboard.swipes, hasLength(1));
    final x = keyboard.swipes.single.x;
    // E is the third letter of the top row and O the ninth: the path is
    // in pitches from Q, as it is on an unsplit keyboard.
    expect(x.first, closeTo(2, 0.01));
    expect(x.last, closeTo(8, 0.01));
    for (var i = 1; i < x.length; i++) {
      expect(x[i], greaterThanOrEqualTo(x[i - 1]));
    }
    // Only letters tick: T, Y, U, I and O after R, where the swipe began,
    // and not the cluster's keys between T and Y.
    expect(keyboard.swipeKeys, 5);
  });
}

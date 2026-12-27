import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// asama in landscape: 2688 x 1216 pixels at 2.25.
const _ratio = 2.25;
const _asama = Size(2688 / _ratio, 1216 / _ratio);

/// Shows the sheet keyboard [height] tall at the bottom of [view]; its keys
/// go to [keys].
Future<void> _show(
  WidgetTester tester, {
  required double height,
  required List<ShellOskKeyIntent> keys,
  Size view = _asama,
}) async {
  tester.view.physicalSize = view * _ratio;
  tester.view.devicePixelRatio = _ratio;
  addTearDown(tester.view.reset);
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
            child: ShellOskPanel(
              layoutName: 'English (US)',
              onNextLayout: () {},
              onKey: keys.add,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The key named [label] for assistive technology.
Rect _key(WidgetTester tester, String label) => tester.getRect(
  find
      .byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.button == true &&
            widget.properties.label == label,
      )
      .first,
);

/// Each row's pair: the letter key nearest the middle, then the block key
/// beside it, left to right.
const _leftPairs = [('t', '7'), ('g', '4'), ('v', '1'), ('Super', '0')];
const _rightPairs = [('Delete', 'h'), ('Alt', 'b'), ('Right', 'Space')];

/// A landscape view too narrow to split: the shortcut keys at its sides.
const _narrow = Size(700, 400);

/// The same beside the side blocks: the block key, then the row key.
const _sideLeftPairs = [('Tab', 'Shift'), ('Alt', 'Numbers and symbols')];
const _sideRightPairs = [('Backspace', 'Up'), ('Enter', 'Left')];

/// The narrowest gap between each pair, which must be [wing], and none
/// narrower.
void _expectWingGap(
  WidgetTester tester,
  List<List<(String, String)>> sides,
  double wing,
) {
  double gap((String, String) pair) =>
      _key(tester, pair.$2).left - _key(tester, pair.$1).right;
  for (final side in sides) {
    final gaps = side.map(gap).toList();
    expect(gaps.reduce((a, b) => a < b ? a : b), closeTo(wing, 0.01));
    expect(gaps.every((gap) => gap >= wing - 0.01), isTrue);
  }
}

void main() {
  // asama, and a tablet whose taller board has the wider key gap.
  for (final (view, height, keyGap, wing) in [
    (_asama, 274.0, 5.0, 12.5),
    (const Size(1600, 1000), 420.0, 6.0, 15.0),
  ]) {
    testWidgets(
      'the middle blocks stand a wing gap of $wing clear of the halves '
      '(key gap $keyGap)',
      (tester) async {
        expect(ReferenceShellMetrics.oskSplit(view, split: true), isTrue);
        await _show(tester, view: view, height: height, keys: []);
        // The rows keep their stagger: the nearest row is a wing gap clear,
        // and none comes closer.
        _expectWingGap(tester, [_leftPairs, _rightPairs], wing);
        // Keys in a row keep the plain key gap.
        expect(
          _key(tester, '8').left - _key(tester, '7').right,
          closeTo(keyGap, 0.01),
        );
      },
    );
  }

  // Each pair's keys, left to right, and what a touch on each sends.
  for (final (view, height, pairs) in [
    (_asama, 274.0, [('g', '4', 'g', '4'), ('Delete', 'h', 'Delete', 'h')]),
    (_narrow, 200.0, [('Enter', 'Left', 'Return', 'Left')]),
  ]) {
    testWidgets('a touch in a wing gap goes to the nearer key ($view)', (
      tester,
    ) async {
      final keys = <ShellOskKeyIntent>[];
      await _show(tester, view: view, height: height, keys: keys);
      Future<String?> tapAt(double x, double y) async {
        keys.clear();
        await tester.tapAt(Offset(x, y));
        await tester.pump(const Duration(milliseconds: 500));
        return keys.isEmpty ? null : (keys.last.text ?? keys.last.key);
      }

      for (final (first, second, sentFirst, sentSecond) in pairs) {
        final a = _key(tester, first);
        final b = _key(tester, second);
        final y = a.center.dy;
        final width = b.left - a.right;
        final nearA = await tapAt(a.right + width * 0.25, y);
        final nearB = await tapAt(b.left - width * 0.25, y);
        expect(
          [nearA, nearB],
          [sentFirst, sentSecond],
          reason: 'between $first and $second',
        );
      }
    });
  }

  testWidgets('the side blocks stand a wing gap clear of the rows', (
    tester,
  ) async {
    expect(ReferenceShellMetrics.oskShortcutsAtSides(_narrow, split: true), isTrue);
    await _show(tester, view: _narrow, height: 200, keys: []);
    _expectWingGap(tester, [_sideLeftPairs, _sideRightPairs], 12.5);
  });
}

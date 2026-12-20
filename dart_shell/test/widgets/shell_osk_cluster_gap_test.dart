import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// asama in landscape: 2688 x 1216 pixels at 2.25.
const _ratio = 2.25;
const _asama = Size(2688 / _ratio, 1216 / _ratio);

/// Shows the split board [height] tall at the bottom of [view]; its keys go
/// to [keys].
Future<void> _show(
  WidgetTester tester, {
  required double height,
  required List<ShellOskKeyIntent> keys,
  Size view = _asama,
}) async {
  tester.view.physicalSize = view * _ratio;
  tester.view.devicePixelRatio = _ratio;
  addTearDown(tester.view.reset);
  expect(ReferenceShellMetrics.oskSplit(view), isTrue);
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
        await _show(tester, view: view, height: height, keys: []);
        double gap((String, String) pair) =>
            _key(tester, pair.$2).left - _key(tester, pair.$1).right;
        final left = _leftPairs.map(gap).toList();
        final right = _rightPairs.map(gap).toList();
        // The rows keep their stagger: the nearest row is a wing gap clear,
        // and none comes closer.
        for (final side in [left, right]) {
          expect(side.reduce((a, b) => a < b ? a : b), closeTo(wing, 0.01));
          expect(side.every((gap) => gap >= wing - 0.01), isTrue);
        }
        // Keys in a row keep the plain key gap.
        expect(
          _key(tester, '8').left - _key(tester, '7').right,
          closeTo(keyGap, 0.01),
        );
      },
    );
  }

  testWidgets('a touch in a wing gap goes to the nearer key', (tester) async {
    final keys = <ShellOskKeyIntent>[];
    await _show(tester, height: 274, keys: keys);
    Future<String?> tapAt(double x, double y) async {
      keys.clear();
      await tester.tapAt(Offset(x, y));
      await tester.pump(const Duration(milliseconds: 500));
      return keys.isEmpty ? null : (keys.last.text ?? keys.last.key);
    }

    for (final (first, second) in [('g', '4'), ('Delete', 'h')]) {
      final a = _key(tester, first);
      final b = _key(tester, second);
      final y = a.center.dy;
      final width = b.left - a.right;
      final nearA = await tapAt(a.right + width * 0.25, y);
      final nearB = await tapAt(b.left - width * 0.25, y);
      expect(
        [nearA, nearB],
        [first, second],
        reason: 'between $first and $second',
      );
    }
  });
}

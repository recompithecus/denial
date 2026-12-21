import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/osk_strip_row.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// asama in portrait: 1216 x 2688 px at 2.25.
const _asama = Size(1216 / 2.25, 2688 / 2.25);
const _ratio = 2.25;

double _panelHeight(Size view, {required bool shortcuts}) =>
    ReferenceShellMetrics.edgePanelHeight(
      view,
      shortcuts: shortcuts,
      split: true,
    ) -
    ReferenceShellMetrics.oskHandleHeight;

/// Shows the sheet at the bottom of [view] with suggestions and the
/// terminal row as [shortcuts] says; every key it sends lands in [sent].
Future<void> _show(
  WidgetTester tester, {
  required List<ShellOskKeyIntent> sent,
  Size view = _asama,
  bool shortcuts = true,
  List<bool>? toggled,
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
            height: _panelHeight(view, shortcuts: shortcuts),
            child: ShellOskPanel(
              onKey: sent.add,
              predictions: const Stream.empty(),
              inputMethodPanels: const Stream.empty(),
              shortcuts: shortcuts,
              onShortcutsChanged: toggled?.add,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The row's keys, by their names for assistive technology, left to right.
Finder _rowKey(String label) => find.descendant(
  of: find.byType(ListView),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        widget.properties.label == label,
  ),
);

List<String> _rowLabels(WidgetTester tester) {
  final caps = find
      .descendant(
        of: find.byType(ListView),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.button == true &&
              widget.properties.label != null,
        ),
      )
      .evaluate()
      .toList();
  caps.sort(
    (a, b) => tester
        .getRect(find.byWidget(a.widget))
        .left
        .compareTo(tester.getRect(find.byWidget(b.widget)).left),
  );
  return [for (final c in caps) (c.widget as Semantics).properties.label!];
}

void main() {
  group('the row plan', () {
    test('at asama the first eight fit with a ninth peeking', () {
      // 540 lp: the strip's middle is 540 - 2 x 56; letters 52.9 lp apart.
      final plan = OskStripRowPlan.of(width: 428, letterPitch: 52.9, gap: 5);
      expect(plan.pitch, closeTo(428 / 8.4, 0.01));
      expect(plan.keys, OskStripRowPlan.order);
      expect(428 / plan.pitch, greaterThan(8));
      expect(428 / plan.pitch, lessThan(9));
    });

    test('with room to spare a key has a letter key\'s pitch', () {
      final plan = OskStripRowPlan.of(width: 900, letterPitch: 59, gap: 6);
      expect(plan.pitch, 59);
      expect(plan.capWidth, 53);
      expect(plan.contentWidth, 17 * 59 + 6);
      expect(plan.capLeft(0), 6);
      expect(plan.capLeft(1), 65);
    });

    test('the pitch never goes under 34 lp; then the arrows lead', () {
      final narrow = OskStripRowPlan.of(width: 248, letterPitch: 33, gap: 5);
      expect(narrow.pitch, OskStripRowPlan.minPitch);
      expect(narrow.keys.take(4), [
        OskStripKey.left,
        OskStripKey.up,
        OskStripKey.down,
        OskStripKey.right,
      ]);
      expect(narrow.keys.toSet(), OskStripKey.values.toSet());
    });

    test('one lp either side of eight keys of room at the minimum', () {
      final eight = OskStripRowPlan.minPitch * 8;
      final at = OskStripRowPlan.of(width: eight, letterPitch: 59, gap: 5);
      final under = OskStripRowPlan.of(
        width: eight - 1,
        letterPitch: 59,
        gap: 5,
      );
      expect(at.keys, OskStripRowPlan.order);
      expect(under.keys, OskStripRowPlan.narrowOrder);
    });

    test('no room gives the minimum pitch, not a crash', () {
      final none = OskStripRowPlan.of(width: -3, letterPitch: 59, gap: 5);
      expect(none.pitch, OskStripRowPlan.minPitch);
    });
  });

  test('the keyboard keeps its height with the row shown', () {
    for (final view in [_asama, const Size(360, 800), const Size(608, 1344)]) {
      expect(
        ReferenceShellMetrics.edgePanelHeight(
          view,
          shortcuts: true,
          split: true,
        ),
        ReferenceShellMetrics.edgePanelHeight(
          view,
          shortcuts: false,
          split: true,
        ),
      );
    }
  });

  testWidgets('the row stands in the strip, above the letters', (tester) async {
    await _show(tester, sent: []);
    expect(_rowLabels(tester).take(4), ['Escape', 'Tab', 'Control', 'Alt']);
    final esc = tester.getRect(_rowKey('Escape'));
    expect(esc.height, OskStripRowPlan.capHeight);
    final q = tester.getRect(find.text('q'));
    expect(esc.bottom, lessThan(q.top));
    // The ninth key peeks past the strip's middle.
    final ninth = tester.getRect(_rowKey('|'));
    expect(ninth.left, lessThan(_asama.width - 56));
    expect(ninth.right, greaterThan(_asama.width - 56));
  });

  testWidgets('a held Ctrl goes with the next key, then lets go', (
    tester,
  ) async {
    final sent = <ShellOskKeyIntent>[];
    await _show(tester, sent: sent);
    await tester.tap(_rowKey('Control'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Semantics>(_rowKey('Control')).properties.selected,
      isTrue,
    );
    await tester.tap(find.text('c'));
    await tester.pumpAndSettle();
    expect(sent.last.key, 'c');
    expect(sent.last.ctrl, isTrue);
    await tester.tap(_rowKey('Escape'));
    await tester.pumpAndSettle();
    expect(sent.last.key, 'Escape');
    expect(sent.last.ctrl, isFalse);
  });

  testWidgets('a symbol types; Alt latches onto an arrow', (tester) async {
    final sent = <ShellOskKeyIntent>[];
    await _show(tester, sent: sent);
    // The ninth key peeks out from under the toggle: tap its visible part.
    await tester.tapAt(
      tester.getRect(_rowKey('|')).centerLeft + const Offset(6, 0),
    );
    await tester.pumpAndSettle();
    expect(sent.last.text, '|');
    await tester.tap(_rowKey('Alt'));
    await tester.pumpAndSettle();
    final left = _rowLabels(tester)[4];
    await tester.tap(_rowKey(left));
    await tester.pumpAndSettle();
    expect(sent.last.key, 'Left');
    expect(sent.last.alt, isTrue);
  });

  testWidgets('the row scrolls to the last keys', (tester) async {
    final sent = <ShellOskKeyIntent>[];
    await _show(tester, sent: sent);
    await tester.drag(find.byType(ListView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(_rowKey('Delete'));
    await tester.pumpAndSettle();
    expect(sent.last.key, 'Delete');
  });

  testWidgets('releaseModifiers lets go of a held Ctrl and Alt', (
    tester,
  ) async {
    await _show(tester, sent: []);
    await tester.tap(_rowKey('Control'));
    await tester.tap(_rowKey('Alt'));
    await tester.pumpAndSettle();
    final panel = tester.state(find.byType(ShellOskPanel)) as dynamic;
    expect(panel.releaseModifiers(), isTrue);
    await tester.pumpAndSettle();
    for (final name in ['Control', 'Alt']) {
      expect(
        tester.widget<Semantics>(_rowKey(name)).properties.selected,
        isFalse,
      );
    }
    expect(panel.releaseModifiers(), isFalse);
  });

  testWidgets('the toggle brings the suggestions back', (tester) async {
    final toggled = <bool>[];
    await _show(tester, sent: [], toggled: toggled);
    expect(find.byType(ListView), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Shortcut keys'));
    expect(toggled, [false]);
    await _show(tester, sent: [], shortcuts: false);
    expect(find.byType(ListView), findsNothing);
  });
}

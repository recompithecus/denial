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
      shape: (split: true, height: 1.0),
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
  test('the keyboard keeps its height with the row shown', () {
    for (final view in [_asama, const Size(360, 800), const Size(608, 1344)]) {
      expect(
        ReferenceShellMetrics.edgePanelHeight(
          view,
          shortcuts: true,
          shape: (split: true, height: 1.0),
        ),
        ReferenceShellMetrics.edgePanelHeight(
          view,
          shortcuts: false,
          shape: (split: true, height: 1.0),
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
    // The row starts at the letter rows' edge: esc over q.
    final qKey = tester.getRect(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.button == true &&
                widget.properties.label == 'q',
          )
          .first,
    );
    expect(esc.left, closeTo(qKey.left, 0.5));
    // Nine keys are in view; the tenth is past the toggle's edge.
    final toggle = _asama.width - 56;
    expect(tester.getRect(_rowKey('|')).right, lessThan(toggle));
    expect(_rowKey('~'), findsNothing);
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

  testWidgets('a held arrow repeats, but acts once with a Shift for one key', (
    tester,
  ) async {
    final sent = <ShellOskKeyIntent>[];
    await _show(tester, sent: sent);
    Future<void> hold() async {
      final finger = await tester.startGesture(
        tester.getCenter(_rowKey('Left')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      for (var step = 0; step < 20; step++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await finger.up();
      await tester.pumpAndSettle();
    }

    await hold();
    expect(sent.length, greaterThan(3));
    sent.clear();
    await tester.tap(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.button == true &&
            widget.properties.label == 'Shift',
      ),
    );
    await tester.pumpAndSettle();
    await hold();
    expect([for (final intent in sent) intent.key], ['Left']);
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

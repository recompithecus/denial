import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/osk_strip_halves.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The landscape views layout C is checked at, with their pixel ratios.
const _asama = (
  name: 'asama',
  view: Size(2688 / 2.25, 1216 / 2.25),
  ratio: 2.25,
);
const _wide = (name: '1344 x 608', view: Size(1344, 608), ratio: 2.0);
const _narrow = (name: '720 x 400', view: Size(720, 400), ratio: 1.0);
const _views = [_asama, _wide, _narrow];

const _candidates = DenialInputMethodPanel(
  candidates: ['你', '好', '呢'],
  preedit: 'ni',
);

/// The keyboard sheet's height for [view], less its handle.
double _panelHeight(Size view, {required bool halves}) =>
    ReferenceShellMetrics.edgePanelHeight(
      view,
      shortcuts: false,
      shape: (split: true, height: 1.0),
      stripOverHalves: halves,
    ) -
    ReferenceShellMetrics.oskHandleHeight;

/// Shows the split board at the bottom of [view] as the sheet does: with
/// suggestions, layout C's strip where [halves], and [touchpad] between
/// the halves.
Future<void> _show(
  WidgetTester tester, {
  required Size view,
  required double ratio,
  required bool halves,
  Widget? touchpad,
  DenialInputMethodPanel inputMethodPanel = DenialInputMethodPanel.empty,
}) async {
  tester.view.physicalSize = view * ratio;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  expect(ReferenceShellMetrics.oskSplit(view, split: true), isTrue);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ShellTheme(
        data: const ShellThemeData(),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: _panelHeight(view, halves: halves),
            child: ShellOskPanel(
              onKey: (_) {},
              predictions: const Stream.empty(),
              inputMethodPanels: const Stream.empty(),
              inputMethodPanel: inputMethodPanel,
              touchpad: touchpad,
              stripOverHalves: halves,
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

/// Every key's rect, by its name.
Map<String, Rect> _keys(WidgetTester tester) => {
  for (final element
      in find
          .byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.button == true &&
                widget.properties.label != null,
          )
          .evaluate())
    (element.widget as Semantics).properties.label!: tester.getRect(
      find.byWidget(element.widget),
    ),
};

OskHalvesSlots _slots(WidgetTester tester) =>
    tester.widget<OskHalvesStrip>(find.byType(OskHalvesStrip)).slots;

void main() {
  for (final (:name, :view, :ratio) in _views) {
    group('layout C at $name', () {
      test('the keyboard is 40 lp taller; between, it is not', () {
        final between = ReferenceShellMetrics.edgePanelHeight(
          view,
          shortcuts: false,
          shape: (split: true, height: 1.0),
        );
        final halves = ReferenceShellMetrics.edgePanelHeight(
          view,
          shortcuts: false,
          shape: (split: true, height: 1.0),
          stripOverHalves: true,
        );
        expect(halves - between, ReferenceShellMetrics.oskHalvesStripHeight);
        expect(ReferenceShellMetrics.oskHalvesStripHeight, 40);
      });

      test('osk.height sizes the keys; the strip keeps its height', () {
        double height(double keys, {required bool halves}) =>
            ReferenceShellMetrics.edgePanelHeight(
              view,
              shortcuts: false,
              shape: (split: true, height: keys),
              stripOverHalves: halves,
            );
        expect(
          height(1.2, halves: false),
          greaterThan(height(1, halves: false)),
        );
        expect(
          height(1.2, halves: true) - height(1.2, halves: false),
          closeTo(ReferenceShellMetrics.oskHalvesStripHeight, 0.01),
        );
      });

      testWidgets('the keys keep their size and move down by the strip', (
        tester,
      ) async {
        await _show(tester, view: view, ratio: ratio, halves: false);
        final before = _keys(tester);
        await _show(tester, view: view, ratio: ratio, halves: true);
        final after = _keys(tester);
        expect(after.keys.toSet(), before.keys.toSet());
        // Both boards stand on the view's bottom edge; C's is 40 lp taller
        // at its top, so each key is where it was.
        for (final name in before.keys) {
          expect(after[name], before[name], reason: name);
        }
      });

      testWidgets('the strip runs along the top edge, a word over each '
          'half and none over the middle', (tester) async {
        await _show(tester, view: view, ratio: ratio, halves: true);
        final strip = tester.getRect(find.byType(OskHalvesStrip));
        final panelTop = view.height - _panelHeight(view, halves: true);
        expect(strip.top, panelTop);
        expect(strip.height, 40);
        expect(strip.width, view.width);

        final slots = _slots(tester);
        final q = _key(tester, 'q'), t = _key(tester, 't');
        final y = _key(tester, 'y'), p = _key(tester, 'p');
        // No microphone yet: the left word takes its room.
        expect(slots.mic, isNull);
        expect(slots.left.left, q.left);
        expect(slots.left.right, t.right);
        expect(slots.best.left, y.left);
        expect(slots.third.right, p.right);
        expect(slots.best.width, closeTo(slots.third.width, 0.01));
        // The best word stands over the space bar.
        final space = _key(tester, 'Space');
        expect(slots.best.center.dx, greaterThan(space.left));
        expect(slots.best.center.dx, lessThan(space.right));
        // The middle, Esc Tab Del's column, has no target.
        final esc = _key(tester, 'Escape');
        final delete = _key(tester, 'Delete');
        expect(slots.left.right, lessThan(esc.left));
        expect(slots.best.left, greaterThan(delete.right));
        // ignore: avoid_print
        print(
          '$name: panel ${_panelHeight(view, halves: true) + 24}, '
          'left ${slots.left.width.toStringAsFixed(1)}, '
          'best ${slots.best.width.toStringAsFixed(1)}, '
          'third ${slots.third.width.toStringAsFixed(1)}',
        );
      });

      testWidgets('the row over the Esc, Tab, Delete block stays empty', (
        tester,
      ) async {
        await _show(tester, view: view, ratio: ratio, halves: true);
        final esc = _key(tester, 'Escape');
        final delete = _key(tester, 'Delete');
        final strip = tester.getRect(find.byType(OskHalvesStrip));
        final above = Rect.fromLTRB(
          esc.left,
          strip.bottom,
          delete.right,
          esc.top,
        );
        for (final MapEntry(:key, :value) in _keys(tester).entries) {
          expect(value.overlaps(above), isFalse, reason: key);
        }
      });

      testWidgets('an input method\'s candidates run across the strip', (
        tester,
      ) async {
        await _show(
          tester,
          view: view,
          ratio: ratio,
          halves: true,
          inputMethodPanel: _candidates,
        );
        expect(find.byType(OskHalvesStrip), findsNothing);
        final q = _key(tester, 'q'), p = _key(tester, 'p');
        final panelTop = view.height - _panelHeight(view, halves: true);
        final list = tester.getRect(find.byType(ListView));
        expect(list.top, panelTop);
        expect(list.bottom, panelTop + 40);
        expect(list.left, greaterThan(q.left));
        expect(list.right, lessThanOrEqualTo(p.right));
        final first = tester.getRect(find.text('你'));
        expect(first.left, lessThan(_key(tester, 'Escape').left));
      });
    });
  }

  testWidgets('desktop mode keeps the touchpad between the halves', (
    tester,
  ) async {
    const pad = ColoredBox(key: ValueKey('touchpad'), color: Colors.black);
    await _show(tester, view: _wide.view, ratio: _wide.ratio, halves: true);
    final plain = _slots(tester);
    await _show(
      tester,
      view: _wide.view,
      ratio: _wide.ratio,
      halves: true,
      touchpad: pad,
    );
    final touchpad = tester.getRect(find.byKey(const ValueKey('touchpad')));
    final strip = tester.getRect(find.byType(OskHalvesStrip));
    final slots = _slots(tester);
    expect(touchpad.top, greaterThanOrEqualTo(strip.bottom));
    expect(touchpad.left, greaterThan(slots.left.right));
    expect(touchpad.right, lessThan(slots.best.left));
    expect(slots.left, plain.left);
    expect(slots.best, plain.best);
    expect(slots.third, plain.third);
  });

  testWidgets('off, the suggestions stay between the halves', (tester) async {
    await _show(
      tester,
      view: _wide.view,
      ratio: _wide.ratio,
      halves: false,
      inputMethodPanel: _candidates,
    );
    expect(find.byType(OskHalvesStrip), findsNothing);
    final candidate = tester.getRect(find.text('你'));
    expect(candidate.left, greaterThan(_key(tester, 't').right));
    expect(candidate.right, lessThan(_key(tester, 'y').left));
    expect(
      ReferenceShellMetrics.edgePanelHeight(
        _wide.view,
        shortcuts: false,
        shape: (split: true, height: 1.0),
      ),
      274,
    );
  });

  group('slots', () {
    test(
      'the microphone, where there is one, takes the left word\'s start',
      () {
        OskHalvesSlots over({required bool mic}) => OskHalvesSlots.over(
          leftStart: 32,
          leftEnd: 326,
          rightStart: 1018,
          rightEnd: 1312,
          height: 40,
          mic: mic,
        );
        final without = over(mic: false), withMic = over(mic: true);
        expect(without.left, const Rect.fromLTRB(32, 0, 326, 40));
        expect(withMic.mic, const Rect.fromLTRB(32, 0, 80, 40));
        expect(withMic.left, const Rect.fromLTRB(80, 0, 326, 40));
        expect(
          without.left.width - withMic.left.width,
          OskHalvesSlots.micWidth,
        );
        expect(without.best, const Rect.fromLTRB(1018, 0, 1165, 40));
        expect(without.third, const Rect.fromLTRB(1165, 0, 1312, 40));
        expect(without.words, const Rect.fromLTRB(32, 0, 1312, 40));
      },
    );
  });

  group('words', () {
    final style = ShellText.cardTitle.copyWith(
      fontSize: OskHalvesStrip.wordSize,
    );

    test('a word that fits keeps its size', () {
      expect(fittedWordSize('the', style, 110), OskHalvesStrip.wordSize);
    });

    test('a long word shrinks to fit, down to 12 lp', () {
      final shrunk = fittedWordSize('internationally', style, 110);
      expect(shrunk, lessThan(OskHalvesStrip.wordSize));
      expect(shrunk, greaterThanOrEqualTo(OskHalvesStrip.minWordSize));
      expect(
        fittedWordSize(
          'pneumonoultramicroscopicsilicovolcanoconiosis',
          style,
          60,
        ),
        OskHalvesStrip.minWordSize,
      );
    });

    testWidgets('the slots take taps out to the edges, not the middle', (
      tester,
    ) async {
      final picked = <String>[];
      final slots = OskHalvesSlots.over(
        leftStart: 32,
        leftEnd: 326,
        rightStart: 1018,
        rightEnd: 1312,
        height: 40,
      );
      tester.view.physicalSize = const Size(1344, 40);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ShellTheme(
            data: const ShellThemeData(),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 1344,
                height: 40,
                child: OskHalvesStrip(
                  slots: slots,
                  words: const [
                    'best',
                    'second',
                    'pneumonoultramicroscopicsilicovolcanoconiosis',
                  ],
                  autoCommit: true,
                  onSelected: picked.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tapAt(const Offset(4, 20));
      await tester.tapAt(const Offset(1050, 20));
      await tester.tapAt(const Offset(1340, 20));
      await tester.tapAt(const Offset(672, 20));
      expect(picked, [
        'second',
        'best',
        'pneumonoultramicroscopicsilicovolcanoconiosis',
      ]);
      final third = tester.widget<Text>(
        find.text('pneumonoultramicroscopicsilicovolcanoconiosis'),
      );
      expect(third.style!.fontSize, OskHalvesStrip.minWordSize);
      expect(third.overflow, TextOverflow.ellipsis);
      final best = tester.widget<Text>(find.text('best'));
      expect(best.style!.fontWeight, FontWeight.w600);
      expect(best.style!.fontSize, OskHalvesStrip.wordSize);
    });
  });
}

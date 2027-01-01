import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'speech_fake.dart';

/// asama in portrait: 1216 x 2688 px at 2.25.
const _asama = Size(1216 / 2.25, 2688 / 2.25);
const _ratio = 2.25;

/// Shows the sheet with [speech]; every key it sends lands in [sent].
Future<void> _show(
  WidgetTester tester, {
  required SpeechProvider? speech,
  required List<ShellOskKeyIntent> sent,
  bool shortcuts = false,
  VoidCallback? onSettings,
  ValueChanged<bool>? onShift,
}) async {
  tester.view.physicalSize = _asama * _ratio;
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
            height:
                ReferenceShellMetrics.edgePanelHeight(
                  _asama,
                  shortcuts: shortcuts,
                  shape: (split: true, height: 1.0),
                ) -
                ReferenceShellMetrics.oskHandleHeight,
            child: ShellOskPanel(
              onKey: sent.add,
              onShiftChanged: onShift,
              predictions: const Stream.empty(),
              inputMethodPanels: const Stream.empty(),
              shortcuts: shortcuts,
              speech: speech,
              onDictationSettings: onSettings,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.button == true &&
      widget.properties.label == label,
);

void main() {
  testWidgets('no provider, no mic', (tester) async {
    await _show(tester, speech: FakeSpeech(isAvailable: false), sent: []);
    expect(_button('Dictation'), findsNothing);
    await _show(tester, speech: null, sent: []);
    expect(_button('Dictation'), findsNothing);
  });

  testWidgets('the mic stands at the strip\'s start, over the left slot', (
    tester,
  ) async {
    await _show(tester, speech: FakeSpeech(), sent: []);
    final mic = tester.getRect(_button('Dictation'));
    expect(mic.left, 0);
    expect(mic.width, 56);
    expect(mic.bottom, lessThan(tester.getRect(find.text('q')).top));
  });

  testWidgets('a phrase lets go of a Shift held for the arrows', (tester) async {
    final speech = FakeSpeech();
    final sent = <ShellOskKeyIntent>[];
    final shift = <bool>[];
    await _show(tester, speech: speech, sent: sent, onShift: shift.add);
    await tester.tap(_button('Dictation'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Shift'));
    await tester.pumpAndSettle();
    expect(shift, [true]);
    speech.send(const SpeechFinal(1, 0, 'hello'));
    await tester.pumpAndSettle();
    expect(sent.single.text, 'hello');
    expect(shift, [true, false]);
  });

  testWidgets('dictation shows the words heard, then types the phrase', (
    tester,
  ) async {
    final speech = FakeSpeech();
    final sent = <ShellOskKeyIntent>[];
    await _show(tester, speech: speech, sent: sent);
    await tester.tap(_button('Dictation'));
    await tester.pumpAndSettle();
    expect(speech.calls, ['start']);
    expect(_button('Cancel'), findsOneWidget);
    speech.send(const SpeechPartial(1, 0, 'Running late'));
    await tester.pump();
    expect(find.textContaining('Running', findRichText: true), findsWidgets);
    expect(sent, isEmpty);
    speech.send(const SpeechFinal(1, 0, 'Running late.'));
    await tester.pumpAndSettle();
    expect(sent.single.text, 'Running late.');
    speech.send(const SpeechFinal(1, 1, 'See you.'));
    await tester.pumpAndSettle();
    expect(sent.last.text, ' See you.');
  });

  testWidgets('a key ends dictation: the words land before the key', (
    tester,
  ) async {
    final speech = FakeSpeech();
    final sent = <ShellOskKeyIntent>[];
    await _show(tester, speech: speech, sent: sent);
    await tester.tap(_button('Dictation'));
    await tester.pumpAndSettle();
    speech.send(const SpeechPartial(1, 0, 'half a'));
    await tester.pump();
    await tester.tap(find.text('q'));
    await tester.pumpAndSettle();
    expect(sent.map((i) => i.text), ['half a', 'q']);
    expect(speech.calls.last, 'cancel');
    expect(_button('Cancel'), findsNothing);
  });

  testWidgets('starting dictation lets go of a held Ctrl', (tester) async {
    final speech = FakeSpeech();
    await _show(tester, speech: speech, sent: [], shortcuts: true);
    final control = find.descendant(
      of: find.byType(ListView),
      matching: _button('Control'),
    );
    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(control).properties.selected, isTrue);
    await tester.tap(_button('Dictation'));
    await tester.pumpAndSettle();
    // The row gives way while dictating, and returns after.
    expect(find.byType(ListView), findsNothing);
    speech.send(const SpeechStopped(1, 'silence'));
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
    expect(tester.widget<Semantics>(control).properties.selected, isFalse);
  });

  testWidgets('the row starts past the mic', (tester) async {
    await _show(tester, speech: FakeSpeech(), sent: [], shortcuts: true);
    final esc = tester.getRect(
      find.descendant(of: find.byType(ListView), matching: _button('Escape')),
    );
    expect(esc.left, greaterThanOrEqualTo(56));
  });

  testWidgets('an error says what is wrong, with Settings', (tester) async {
    final speech = FakeSpeech();
    var settings = 0;
    await _show(
      tester,
      speech: speech,
      sent: [],
      onSettings: () => settings++,
    );
    await tester.tap(_button('Dictation'));
    await tester.pumpAndSettle();
    speech.send(const SpeechError(1, 'mic-unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Microphone access is off'), findsOneWidget);
    expect(_button('Cancel'), findsNothing);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(settings, 1);
    expect(find.text('Microphone access is off'), findsNothing);
  });
}

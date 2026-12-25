// The on-screen keyboard on a phone of a given size under a theme's tokens,
// for tests that type on it.
import 'dart:async';

import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Denial's theme with the fields of a theme file's `shell` section [json],
/// read as a file is: a value the shell refuses fails the test.
ShellDesignTokens tokensOf(Map<String, Object?> json) {
  final unknown = <String>[];
  final tokens = ShellThemeFile.tokens(json, 'test', unknown);
  expect(unknown, isEmpty);
  return tokens;
}

ShellDesignTokens shapeTokens(
  ShellKeyboardShape shape, [
  Map<String, Object?> json = const {},
]) => tokensOf({
  ...json,
  'components': {'keyboard': shape.name},
});

/// A plain text field that wants neither capitals nor their guess, but does
/// want its spelling corrected.
const oskEditor = DenialTextInputState(
  active: true,
  inputPanelVisible: true,
  legacy: false,
  contentHint: 0x8 | 0x2,
  contentPurpose: 0,
);

/// The keyboard with everything it is told and everything it says.
class OskBoard {
  OskBoard(this.tester, this.size);

  final WidgetTester tester;
  final Size size;
  final sent = <ShellOskKeyIntent>[];
  final asked = <ShellOskWordRequest>[];
  final swiped = <ShellOskSwipe>[];
  final predictions = StreamController<DenialTextPrediction>.broadcast(
    sync: true,
  );
  var layoutsPassed = 0;
  var superHeld = false;
  var _clock = Duration.zero;

  /// Mounts the board, or changes the one that is up. [fresh] forgets what
  /// was typed on it.
  Future<void> show(
    ShellDesignTokens tokens, {
    bool split = true,
    bool shortcuts = false,
    bool language = false,
    double textScale = 1,
    DenialTextInputState? editor,
    Duration change = Duration.zero,
    bool fresh = false,
    ShellColorScheme colors = ShellColorScheme.dark,
    Widget Function(Widget board)? around,
    DenialInputMethodPanel panel = DenialInputMethodPanel.empty,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Resampled, a touch would take its time from the host's clock.
    final gestures = GestureBinding.instance;
    final resampled = gestures.resamplingEnabled;
    gestures.resamplingEnabled = false;
    addTearDown(() => gestures.resamplingEnabled = resampled);
    if (fresh) await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AnimatedShellTheme(
          duration: change,
          data: ShellThemeData(
            colors: colors,
            cornerRadiusScale: 1.2,
            tokens: tokens,
          ),
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: ShellDefaultTextStyle(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: size.width,
                  height:
                      ReferenceShellMetrics.edgePanelHeight(
                        size,
                        shortcuts: shortcuts,
                        shape: (split: split, height: 1),
                      ) -
                      ReferenceShellMetrics.oskHandleHeight,
                  child: (around ?? (board) => board)(
                    ShellOskPanel(
                      layoutName: 'English (US)',
                      onNextLayout: language ? () => layoutsPassed++ : null,
                      onSuperChanged: (held) => superHeld = held,
                      split: split,
                      shortcuts: shortcuts,
                      onKey: sent.add,
                      textInputState: editor,
                      predictions: predictions.stream,
                      inputMethodPanel: panel,
                      onPredict: asked.add,
                      onSwipe: swiped.add,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Answers the last word asked about.
  Future<void> answer({
    String? correction,
    List<String> suggestions = const [],
  }) async {
    predictions.add(
      DenialTextPrediction(
        serial: asked.last.serial,
        word: asked.last.word,
        correction: correction,
        suggestions: suggestions,
        languages: const ['en', 'fr'],
      ),
    );
    await tester.pump();
  }

  Finder get caps => find.descendant(
    of: find.byType(ShellOskPanel),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.button == true &&
          widget.properties.selected != null,
    ),
  );

  /// Every key as it is drawn, in the order they are laid out.
  List<OskCap> get drawn => [
    for (final element in caps.evaluate())
      (
        label: (element.widget as Semantics).properties.label!,
        on: (element.widget as Semantics).properties.selected!,
        rect: drawnRect(element),
        element: element,
      ),
  ];

  Rect rectOf(String label) =>
      drawn.firstWhere((cap) => cap.label == label).rect;

  Future<void> tap(String label, {Duration after = Duration.zero}) =>
      tapAt(rectOf(label).center, after: after);

  /// Taps [after] the last tap: Shift locks on two in quick succession.
  Future<void> tapAt(Offset position, {Duration after = Duration.zero}) async {
    _clock += after;
    final finger = await tester.createGesture();
    await finger.down(position, timeStamp: _clock);
    await finger.up(timeStamp: _clock);
    await tester.pump();
  }

  Future<void> type(String text) async {
    for (final letter in text.split('')) {
      await tap(letter == ' ' ? 'Space' : letter);
    }
  }

  /// What was sent since the last call, one word each.
  List<String> takeSent() {
    final said = [for (final intent in sent) sayIntent(intent)];
    sent.clear();
    return said;
  }

  /// Lets every press, balloon and trail end.
  Future<void> rest() => tester.pump(const Duration(seconds: 2));
}

typedef OskCap = ({String label, bool on, Rect rect, Element element});

String sayIntent(ShellOskKeyIntent intent) => [
  if (intent.ctrl) 'ctrl',
  if (intent.alt) 'alt',
  if (intent.superKey) 'super',
  switch (intent.action) {
    ShellOskKeyAction.text => intent.text,
    ShellOskKeyAction.replace => '${intent.replaced}>${intent.text}',
    ShellOskKeyAction.space when !intent.ctrl && !intent.alt => ' ',
    _ => '<${intent.key}>',
  },
].join('+');

/// Where [element] is drawn on the screen.
Rect drawnRect(Element element) {
  final box = element.renderObject! as RenderBox;
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

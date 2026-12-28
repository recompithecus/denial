import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/osk_app_scale.dart';
import 'package:denial_desktop/src/widgets/osk/shell_osk_panel.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// asama in portrait at its output scale of 2.5.
/// The shape the letters' size was measured on; the test font's wide letters
/// do not fit the outlined caps at every size.
const _flat = ShellDesignTokens(
  id: 'flat',
  components: ShellComponentTokens(keyboard: ShellKeyboardShape.flat),
);

const _ratio = 2.5;
const _view = Size(1216 / _ratio, 2688 / _ratio);

double _height(double appScale, {double keys = 1.0}) =>
    ReferenceShellMetrics.edgePanelHeight(
      _view,
      shortcuts: false,
      shape: (split: true, height: keys),
      appScale: appScale,
    );

/// The sheet's handle and keys at [appScale], as the edge panel draws them.
Future<void> _show(WidgetTester tester, double appScale) async {
  tester.view.physicalSize = _view * _ratio;
  tester.view.devicePixelRatio = _ratio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ShellTheme(
        data: const ShellThemeData(tokens: _flat),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: RepaintBoundary(
            key: const ValueKey('sheet'),
            child: SizedBox(
              height: _height(appScale),
              child: OskAppScale(
                scale: appScale,
                child: Column(
                  children: [
                    const SizedBox(
                      height: ReferenceShellMetrics.oskHandleHeight,
                    ),
                    Expanded(
                      child: ShellOskPanel(
                        onKey: (_) {},
                        predictions: const Stream.empty(),
                        inputMethodPanels: const Stream.empty(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The drawn size of the letter q, and its key's rect, in screen lp.
({double letter, Rect key}) _q(WidgetTester tester) {
  final text = find.text('q');
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final style = (paragraph.text as TextSpan).style!;
  final scale = paragraph.getTransformTo(null).getMaxScaleOnAxis();
  final key = find
      .ancestor(of: text, matching: find.byType(DecoratedBox))
      .first;
  return (letter: style.fontSize! * scale, key: tester.getRect(key));
}

Future<Uint8List> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('sheet')),
  );
  final image = await tester.runAsync(() => boundary.toImage());
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  return bytes!.buffer.asUint8List();
}

void main() {
  group('the sheet\'s height', () {
    test('App size 1 is today\'s height, to the last bit', () {
      expect(
        _height(1.0),
        ReferenceShellMetrics.edgePanelHeight(
          _view,
          shortcuts: false,
          shape: (split: true, height: 1.0),
        ),
      );
    });

    test('it grows with App size', () {
      expect(_height(1.25), closeTo(_height(1.0) * 1.25, 1e-9));
    });

    test('osk.height sizes the keys, then App size the whole sheet', () {
      expect(_height(1.0, keys: 1.2), greaterThan(_height(1.0)));
      expect(
        _height(1.25, keys: 1.2),
        closeTo(_height(1.0, keys: 1.2) * 1.25, 1e-9),
      );
      expect(_height(3.0, keys: 1.3), _view.height);
    });

    test('never past the view', () {
      expect(_height(3.0), _view.height);
    });

    test('a value deniald would not take counts as 1', () {
      expect(_height(0.5), _height(1.0));
      expect(_height(double.nan), _height(1.0));
      expect(ReferenceShellMetrics.oskScale(4), 1.0);
    });
  });

  testWidgets('at App size 1 the scaler adds nothing', (tester) async {
    const child = SizedBox();
    await tester.pumpWidget(const OskAppScale(scale: 1.0, child: child));
    expect(tester.widget(find.byType(SizedBox)), same(child));
    expect(find.byType(FittedBox), findsNothing);
  });

  testWidgets('at App size 1 the sheet draws the same pixels', (tester) async {
    await _show(tester, 1.0);
    final scaled = await _pixels(tester);
    tester.view.physicalSize = _view * _ratio;
    tester.view.devicePixelRatio = _ratio;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShellTheme(
          data: const ShellThemeData(tokens: _flat),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: RepaintBoundary(
              key: const ValueKey('sheet'),
              child: SizedBox(
                height: ReferenceShellMetrics.edgePanelHeight(
                  _view,
                  shortcuts: false,
                  shape: (split: true, height: 1.0),
                ),
                child: Column(
                  children: [
                    const SizedBox(
                      height: ReferenceShellMetrics.oskHandleHeight,
                    ),
                    Expanded(
                      child: ShellOskPanel(
                        onKey: (_) {},
                        predictions: const Stream.empty(),
                        inputMethodPanels: const Stream.empty(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(await _pixels(tester), scaled);
  });

  testWidgets('at App size 1.25 letters and keys are 1.25 times larger', (
    tester,
  ) async {
    await _show(tester, 1.0);
    final one = _q(tester);
    await _show(tester, 1.25);
    final larger = _q(tester);
    // ignore: avoid_print
    print(
      'letter q: ${one.letter} lp at App size 1, '
      '${larger.letter} lp at 1.25; key ${one.key.size} -> ${larger.key.size}',
    );
    expect(larger.letter, closeTo(one.letter * 1.25, 1e-6));
    expect(larger.key.height, closeTo(one.key.height * 1.25, 0.01));
    // The edge padding grows too; the row still spans the view.
    expect(larger.key.left, closeTo(one.key.left * 1.25, 0.01));
  });

  test('the default theme\'s keyboard type, for the record', () {
    final type = const ShellThemeData(tokens: _flat).type(ShellDensity.touch);
    // ignore: avoid_print
    print(
      'default theme: letters ${type.heading.size}, '
      'suggestions ${type.title.size} shell lp',
    );
  });

  testWidgets('a key still takes its touch at App size 1.25', (tester) async {
    final sent = <ShellOskKeyIntent>[];
    tester.view.physicalSize = _view * _ratio;
    tester.view.devicePixelRatio = _ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShellTheme(
          data: const ShellThemeData(tokens: _flat),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: _height(1.25),
              child: OskAppScale(
                scale: 1.25,
                child: ShellOskPanel(onKey: sent.add),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('p'));
    await tester.pumpAndSettle();
    expect(sent.single.text, 'p');
  });
}

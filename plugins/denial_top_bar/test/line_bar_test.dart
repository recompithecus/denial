// The strip a theme can ask for: it holds everything the pills hold, nothing
// covers anything else or leaves the output at any width, and every item
// still opens what it opened.
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bar_scene.dart';

const _line = ShellDesignTokens(
  id: 'line',
  topBar: ShellTopBarTokens(style: ShellTopBarStyle.line),
);

Finder _key(String name) => find.byKey(ValueKey<String>(name));

const _groups = [
  'system-bar-do-not-disturb',
  'system-bar-media',
  'system-bar-load',
  'tray-Syncthing',
  'tray-Beeper',
  'tray-1Password',
  'system-bar-more',
  'system-bar-battery-button',
  'system-bar-clock-button',
];

void _expectApart(WidgetTester tester, Size size, {bool horizontal = true}) {
  expect(tester.takeException(), isNull);
  final view = tester.getRect(find.byType(SingleChildScrollView).first);
  final parts = <String, Rect>{
    'workspaces': view,
    for (final name in _groups)
      if (_key(name).evaluate().isNotEmpty) name: tester.getRect(_key(name)),
  };
  for (final MapEntry(key: name, value: rect) in parts.entries) {
    expect(rect.left, greaterThanOrEqualTo(0), reason: name);
    expect(rect.top, greaterThanOrEqualTo(0), reason: name);
    expect(rect.right, lessThanOrEqualTo(size.width), reason: name);
    expect(rect.bottom, lessThanOrEqualTo(size.height), reason: name);
    for (final MapEntry(key: other, value: beside) in parts.entries) {
      if (other == name) continue;
      expect(rect.overlaps(beside), isFalse, reason: '$name over $other');
    }
  }
  if (horizontal) {
    expect(parts['workspaces']!.left, lessThan(24));
    expect(parts['workspaces']!.width, greaterThanOrEqualTo(24));
  }
}

void main() {
  // 540 and 800 are a phone and the tablet held upright, 1280 the tablet.
  const widths = <double>[
    540, 600, 700, 800, 960, 1024, 1195, 1280, 1366, 1600, 1920, 2560, 3840, //
  ];
  final crowded = BarFacts(
    doNotDisturb: true,
    playing: true,
    title: 'A very long song title that no bar has room for at all',
    workspaces: 9,
    occupied: const {1, 2, 3, 4, 5},
    tray: barStates['many']!.tray,
    gpus: const ['AMD', 'NV'],
    time: '10:49 PM',
  );
  for (final width in widths) {
    for (final (name, facts) in [
      for (final state in barStates.entries) (state.key, state.value),
      ('crowded', crowded),
    ]) {
      testWidgets('$name fits $width', (tester) async {
        final size = Size(width, 600);
        await pumpBar(tester, size, facts: facts, tokens: _line);
        _expectApart(tester, size);
      });
    }
  }

  testWidgets('it folds one step at a time and only when it must', (
    tester,
  ) async {
    var before = 99;
    for (var width = 540.0; width <= 1920; width += 20) {
      await pumpBar(tester, Size(width, 100), tokens: _line);
      expect(tester.takeException(), isNull, reason: '$width');
      final folded = [
        find.textContaining('Nils Frahm'),
        find.text('Fri 25 Dec'),
        _key('system-bar-load'),
        _key('tray-Beeper'),
      ].where((finder) => finder.evaluate().isEmpty).length;
      expect(folded, lessThanOrEqualTo(before), reason: '$width');
      before = folded;
    }
    expect(before, 0);
  });

  testWidgets('large text still fits', (tester) async {
    for (final width in [540.0, 1280.0]) {
      final size = Size(width, 600);
      await pumpBar(tester, size, tokens: _line, textScale: 1.3);
      _expectApart(tester, size);
    }
  });

  for (final side in [PanelEdge.left, PanelEdge.right]) {
    for (final height in [540.0, 800.0, 1080.0]) {
      testWidgets('${side.name} edge, $height high', (tester) async {
        final size = Size(1200, height);
        final services = await pumpBar(
          tester,
          size,
          tokens: _line,
          side: side,
          facts: barStates['on']!,
        );
        _expectApart(tester, size, horizontal: false);
        await tester.tap(_key('system-bar-more'));
        await tester.pumpAndSettle();
        expect(find.text('CPU'), findsOneWidget);
        await tester.tap(_key('system-bar-clock-button'));
        expect(services.calls, ['dashboard']);
      });
    }
  }

  testWidgets('a thinner and a thicker bar keep their items inside', (
    tester,
  ) async {
    for (final thickness in [16.0, 24.0, 64.0]) {
      await pumpBar(
        tester,
        const Size(1280, 600),
        tokens: _line,
        thickness: thickness,
      );
      expect(tester.takeException(), isNull, reason: '$thickness');
      expect(
        tester.getRect(_key('system-bar-clock-button')).bottom,
        lessThanOrEqualTo(thickness),
      );
    }
  });

  for (final width in [540.0, 1280.0, 1920.0]) {
    testWidgets('every item opens what it did at $width', (tester) async {
      final services = await pumpBar(
        tester,
        Size(width, 600),
        tokens: _line,
        facts: barStates['many']!,
      );
      await tester.tap(_key('system-bar-workspace-3'));
      await tester.tap(_key('system-bar-battery-button'));
      // The very edge of the screen hits the clock.
      await tester.tapAt(
        Offset(tester.getCenter(_key('system-bar-clock-button')).dx, 0),
      );
      expect(services.calls, ['workspace 3', 'power settings', 'dashboard']);
      services.calls.clear();

      await tester.tap(_key('system-bar-media'));
      await tester.pumpAndSettle();
      expect(find.text('2:00 / 8:00'), findsOneWidget);
      for (final word in ['Previous track', 'Play', 'Next track']) {
        await tester.tap(find.text(word));
      }
      expect(services.calls, ['previous', 'play or pause', 'next']);
      services.calls.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Next track'), findsNothing);

      if (_key('system-bar-load').evaluate().isNotEmpty) {
        await tester.tap(_key('system-bar-load'));
        await tester.pumpAndSettle();
        expect(find.text('CPU'), findsNWidgets(2));
        await tester.tapAt(Offset(width / 2, 500));
        await tester.pumpAndSettle();
        expect(find.text('CPU'), findsOneWidget);
      }
      if (_key('tray-Beeper').evaluate().isEmpty) {
        await tester.tap(_key('system-bar-more'));
        await tester.pumpAndSettle();
        expect(find.text('AMD'), findsOneWidget);
      }
      await tester.tap(_key('tray-Beeper'));
      expect(services.calls, ['tray Beeper']);
    });
  }

  testWidgets('a second press closes a menu', (tester) async {
    await pumpBar(tester, const Size(540, 600), tokens: _line);
    await tester.tap(_key('system-bar-more'));
    await tester.pumpAndSettle();
    expect(find.text('CPU'), findsOneWidget);
    await tester.tap(_key('system-bar-more'));
    await tester.pumpAndSettle();
    expect(find.text('CPU'), findsNothing);
  });

  testWidgets('the accent is only on what is on', (tester) async {
    Color accent() => ShellTheme.of(tester.element(_key('bar-board'))).accent;
    Iterable<Color?> inks() => [
      for (final icon in tester.widgetList<Icon>(find.byType(Icon))) icon.color,
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        text.style?.color,
    ];
    await pumpBar(tester, const Size(1920, 60), tokens: _line);
    expect(find.text('Do Not Disturb'), findsNothing);
    expect(inks(), isNot(contains(accent())));

    final services = await pumpBar(
      tester,
      const Size(1920, 60),
      tokens: _line,
      facts: barStates['on']!,
    );
    expect(find.text('Do Not Disturb'), findsOneWidget);
    // Its glyph and words, and the music glyph.
    expect(inks().where((ink) => ink == accent()), hasLength(3));
    await tester.tap(find.text('Do Not Disturb'));
    expect(services.calls, ['dashboard']);
  });

  testWidgets('More shows that an app in it asks for the user', (tester) async {
    await pumpBar(
      tester,
      const Size(540, 60),
      tokens: _line,
      facts: BarFacts(
        doNotDisturb: true,
        tray: barStates['many']!.tray,
        trayWantsAttention: true,
      ),
    );
    final context = tester.element(_key('bar-board'));
    expect(
      tester.widget<Text>(find.text('More')).style?.color,
      ShellTheme.of(context).accent,
    );
  });
}

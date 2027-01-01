// The top bar as a strip: everything the cards offer is reachable at every
// width, by pointer from the screen's very edge and by keyboard, a screen
// reader hears what it shows, and a theme may change the shape at any moment,
// a menu open or not.
import 'package:denial_desktop/src/desktop/system_tray_module.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_top_bar/denial_top_bar.dart';
// The strip's own parts, by their keys: the plugin does not offer them.
// ignore_for_file: implementation_imports
import 'package:denial_top_bar/src/strip/strip_menu.dart';
import 'package:denial_top_bar/src/strip/strip_plan.dart';
import 'package:denial_top_bar/src/strip/top_bar_strip.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/surface_scenes.dart';
import 'support/top_bar_scene.dart';

const _widths = [1280.0, 1024.0, 800.0, 640.0, 480.0, 360.0];

Finder _part(StripPart part, [int index = 0]) =>
    find.byKey(stripPartKey(part, index));

Finder _tray(int index) => find.byKey(systemTrayItemButtonKey('tray$index'));

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await _settle(tester);
}

Future<BarFixture> _pump(
  WidgetTester tester, {
  double width = 1280,
  BarFixture? fixture,
  PanelEdge side = PanelEdge.top,
  double thickness = 33,
  ShellTransparencyMode transparency = ShellTransparencyMode.off,
  double textScale = 1,
  TextDirection? direction,
}) async {
  final bar = fixture ?? BarFixture();
  final scene = topBarScene(
    () => bar,
    side: side,
    thickness: thickness,
    marks: barMarks,
  );
  await pumpSurface(
    tester,
    (
      name: scene.name,
      overrides: scene.overrides,
      then: scene.then,
      build: (size, props) => direction == null
          ? scene.build(size, props)
          : Directionality(
              textDirection: direction,
              child: scene.build(size, props),
            ),
    ),
    Size(width, 600),
    stripTokens,
    transparency: transparency,
    textScale: textScale,
  );
  return bar;
}

/// A bar whose theme the test changes, with motion.
class _Switching extends StatefulWidget {
  const _Switching(this.fixture);
  final BarFixture fixture;

  @override
  State<_Switching> createState() => _SwitchingState();
}

class _SwitchingState extends State<_Switching> {
  ShellDesignTokens tokens = ShellDesignTokens.denial;

  void use(ShellDesignTokens next) => setState(() => tokens = next);

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: false),
    child: AnimatedShellTheme(
      data: surfaceTheme(tokens),
      duration: const Duration(milliseconds: 150),
      child: BarOnWallpaper(fixture: widget.fixture, marks: barMarks),
    ),
  );
}

Future<(_SwitchingState, BarFixture)> _pumpSwitching(
  WidgetTester tester,
  ShellDesignTokens first,
) async {
  final fixture = BarFixture();
  await pumpSurface(
    tester,
    (
      name: 'switching',
      overrides: () => const [],
      build: (_, _) => _Switching(fixture),
      then: null,
    ),
    // Wide enough for the cards in the test font, or the workspaces cover some.
    const Size(1600, 600),
    first,
  );
  final state = tester.state<_SwitchingState>(find.byType(_Switching));
  state.use(first);
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  return (state, fixture);
}

Iterable<String> _regions(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DesktopSystemBar)))
        .read(shellInteractionRegistryProvider)
        .surfaces
        .values
        .map((s) {
          return s.debugLabel;
        });

void main() {
  for (final width in _widths) {
    testWidgets('everything is reachable at ${width.toInt()}', (tester) async {
      final bar = await _pump(tester, width: width);

      Future<void> openMoreFor(Finder what) async {
        if (what.evaluate().isEmpty) {
          await _tap(tester, _part(StripPart.more));
        }
      }

      // Every tray item, with its name where the icon is in a menu.
      for (var i = 0; i < 3; i++) {
        await openMoreFor(_tray(i));
        await _tap(tester, _tray(i));
        await _tap(tester, find.text('Pause'));
        expect(bar.calls.last, 'tray ${barTrayItem(i).title} entry 2');
        expect(find.byType(StripMenu), findsNothing);
      }
      // Every workspace.
      for (final i in [3, 1]) {
        if (_part(StripPart.workspace, i).evaluate().isEmpty) {
          await _tap(tester, _part(StripPart.workspaces));
          await _tap(tester, find.text('Workspace $i'));
        } else {
          await _tap(tester, _part(StripPart.workspace, i));
        }
        expect(bar.calls.last, 'workspace $i');
      }
      // The track, its times and its controls, pressed one after another.
      await _tap(tester, _part(StripPart.media));
      final menu = find.byType(StripMenu);
      for (final text in ['Weightless', 'Marconi Union', '2:04 / 8:09']) {
        expect(
          find.descendant(of: menu, matching: find.text(text)),
          findsOneWidget,
        );
      }
      for (final (name, call) in [
        ('Next track', 'next'),
        ('Play', 'playPause'),
        ('Previous track', 'previous'),
      ]) {
        await _tap(tester, find.text(name));
        expect(bar.calls.last, call);
      }
      await _tap(tester, _part(StripPart.media));
      expect(menu, findsNothing);
      // Power settings, through the battery.
      await _tap(tester, _part(StripPart.battery));
      await _tap(tester, find.text('Power settings'));
      expect(bar.calls.last, 'power settings');
      // The load and the marks, on the bar or named in More.
      if (_part(StripPart.load).evaluate().isEmpty) {
        await _tap(tester, _part(StripPart.more));
      }
      for (final text in ['GPU', '4%', 'CPU', '12%']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      if (_part(StripPart.mark).evaluate().isEmpty) {
        expect(find.text('Silent mode'), findsOneWidget);
        expect(find.text('Caffeine'), findsOneWidget);
      } else {
        await _tap(tester, _part(StripPart.mark, 1));
        expect(find.text('Caffeine'), findsOneWidget);
      }
      // The clock opens the dashboard, which has the date.
      await _tap(tester, _part(StripPart.clock));
      expect(bar.calls.last, 'dashboard');
      expect(menu, findsNothing);
      await settleSurface(tester);
    });

    testWidgets('no word is cut at ${width.toInt()}', (tester) async {
      await _pump(
        tester,
        width: width,
        fixture: BarFixture(temperature: 61, load: 1, gpus: 2),
      );
      for (final element in find.byType(RichText).evaluate()) {
        final text = element.renderObject! as dynamic;
        // ignore: avoid_dynamic_calls
        expect(text.didExceedMaxLines, isFalse, reason: '${element.widget}');
      }
      expect(tester.takeException(), isNull);
      await settleSurface(tester);
    });
  }

  testWidgets('a part is hit from the edge of the screen to the bar\'s other '
      'edge', (tester) async {
    for (final (side, edge, far) in [
      (PanelEdge.top, 0.0, 32.5),
      (PanelEdge.bottom, 599.5, 567.5),
    ]) {
      for (final y in [edge, far]) {
        final bar = await _pump(tester, side: side);
        final clock = tester.getRect(_part(StripPart.clock));
        await tester.tapAt(Offset(clock.left + 1, y));
        await tester.tapAt(Offset(clock.right - 1, y));
        expect(bar.calls, ['dashboard', 'dashboard'], reason: '$side $y');
        await tester.tapAt(
          Offset(tester.getCenter(_part(StripPart.workspace, 4)).dx, y),
        );
        expect(bar.calls.last, 'workspace 4');
        final tray = tester.getRect(_tray(2));
        await tester.tapAt(Offset(tray.left + 1, y));
        await _settle(tester);
        expect(find.text('Open 1Password'), findsOneWidget);
        await settleSurface(tester);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('a part\'s words stand in the middle of its pill', (
    tester,
  ) async {
    await _pump(tester);
    final part = _part(StripPart.media);
    final slot = tester.getRect(part);
    final glyph = tester.getRect(
      find.descendant(of: part, matching: find.byType(Icon)),
    );
    final title = tester.getRect(find.text('Weightless'));
    expect(glyph.left - slot.left, 6);
    expect(slot.right - title.right, moreOrLessEquals(6, epsilon: 1));
    expect(title.left - glyph.right, 6);
    expect(title.center.dy, moreOrLessEquals(slot.center.dy, epsilon: 0.5));
    await settleSurface(tester);
  });

  testWidgets('it holds from the thinnest to the thickest bar, on every side, '
      'with large text and right to left', (tester) async {
    for (final thickness in [24.0, 33.0, 112.0]) {
      for (final side in [
        PanelEdge.top,
        PanelEdge.bottom,
        PanelEdge.left,
        PanelEdge.right,
      ]) {
        for (final (scale, direction) in [
          (1.0, null),
          (2.0, null),
          (1.0, TextDirection.rtl),
        ]) {
          final bar = await _pump(
            tester,
            width: 700,
            thickness: thickness,
            side: side,
            textScale: scale,
            direction: direction,
            fixture: BarFixture(temperature: 61),
          );
          final why = '$side $thickness $scale $direction';
          expect(tester.takeException(), isNull, reason: why);
          await _tap(tester, _part(StripPart.battery));
          expect(tester.takeException(), isNull, reason: why);
          final menu = tester.getRect(find.text('Power settings'));
          expect(
            const Rect.fromLTWH(0, 0, 700, 600).contains(menu.center),
            isTrue,
            reason: why,
          );
          await _tap(tester, find.text('Power settings'));
          expect(bar.calls, ['power settings'], reason: why);
          await tester.pumpWidget(const SizedBox());
        }
      }
    }
    await settleSurface(tester);
  });

  testWidgets('the keyboard reaches and works every part', (tester) async {
    final bar = await _pump(tester);
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await _settle(tester);
    }

    // Three tray items, then workspace 1, 2.
    for (var i = 0; i < 5; i++) {
      await key(LogicalKeyboardKey.tab);
    }
    await key(LogicalKeyboardKey.enter);
    expect(bar.calls.last, 'workspace 2');
    // 3, 4, then the media.
    for (var i = 0; i < 3; i++) {
      await key(LogicalKeyboardKey.tab);
    }
    final media = FocusManager.instance.primaryFocus;
    await key(LogicalKeyboardKey.enter);
    expect(find.byType(StripMenu), findsOneWidget);
    expect(_regions(tester), contains('Top bar menu outside presses'));
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.space);
    expect(bar.calls.last, 'playPause');
    await key(LogicalKeyboardKey.escape);
    expect(find.byType(StripMenu), findsNothing);
    expect(FocusManager.instance.primaryFocus, media);
    // Two marks, the battery, the clock.
    for (var i = 0; i < 4; i++) {
      await key(LogicalKeyboardKey.tab);
    }
    await key(LogicalKeyboardKey.enter);
    expect(bar.calls.last, 'dashboard');
    // The first tray item's menu, by keyboard.
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.enter);
    expect(find.text('Open Signal'), findsOneWidget);
    await settleSurface(tester);
  });

  testWidgets('a screen reader hears what each part shows', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    for (final (label, button) in [
      ('Signal', true),
      ('Workspace 1, occupied, active', true),
      ('Workspace 4, empty', true),
      ('Media controls, Weightless', true),
      ('Silent mode', true),
      ('Battery, Discharging 83%', true),
      ('GPU 4%', false),
      ('CPU 12%', false),
      ('Fri 18 Dec 10:49, Open Dashboard', true),
    ]) {
      final node = find.bySemanticsLabel(
        RegExp('^${RegExp.escape(label)}\$', caseSensitive: false),
      );
      expect(node, findsOneWidget, reason: label);
      expect(
        tester.getSemantics(node).flagsCollection.isButton,
        button,
        reason: label,
      );
    }
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('a press outside closes a menu, and one on its part', (
    tester,
  ) async {
    final bar = await _pump(tester);
    for (final close in [
      () => tester.tapAt(const Offset(300, 500)),
      () => tester.tapAt(const Offset(450, 16)),
      () => tester.tap(_part(StripPart.battery)),
    ]) {
      await _tap(tester, _part(StripPart.battery));
      expect(find.byType(StripMenu), findsOneWidget);
      await close();
      await _settle(tester);
      expect(find.byType(StripMenu), findsNothing);
    }
    // From one menu to another, the tray's included.
    await _tap(tester, _part(StripPart.battery));
    await _tap(tester, _part(StripPart.media));
    expect(find.text('Next track'), findsOneWidget);
    expect(find.text('Power settings'), findsNothing);
    await _tap(tester, _tray(0));
    expect(find.byType(StripMenu), findsNothing);
    expect(find.text('Open Signal'), findsOneWidget);
    await _tap(tester, _part(StripPart.battery));
    expect(find.text('Open Signal'), findsNothing);
    expect(bar.calls, isEmpty);
    await settleSurface(tester);
  });

  testWidgets('a menu whose part leaves goes with it', (tester) async {
    final bar = await _pump(tester);
    await _tap(tester, _part(StripPart.battery));
    ProviderScope.containerOf(tester.element(find.byType(TopBarStrip)))
        .read(bar.battery.notifier)
        .put(BarFixture.noBattery);
    await _settle(tester);
    expect(find.byType(StripMenu), findsNothing);
    expect(_part(StripPart.battery), findsNothing);
    expect(tester.takeException(), isNull);
    await settleSurface(tester);
  });

  testWidgets('the shape changes live, whatever menu is open', (tester) async {
    final opened = <(ShellDesignTokens, Finder, String)>[
      (stripTokens, _part(StripPart.battery), 'Power settings'),
      (stripTokens, _part(StripPart.media), 'Next track'),
      (stripTokens, _tray(0), 'Open Signal'),
      (
        ShellDesignTokens.denial,
        find.byIcon(Icons.music_note_rounded).first,
        '2:04',
      ),
      (ShellDesignTokens.denial, _tray(0), 'Open Signal'),
    ];
    for (final (from, item, shown) in opened) {
      final to = identical(from, stripTokens)
          ? ShellDesignTokens.denial
          : stripTokens;
      final (state, bar) = await _pumpSwitching(tester, from);
      await _tap(tester, item);
      expect(find.text(shown), findsOneWidget, reason: '${from.id} $shown');
      state.use(to);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: '${from.id} $shown');
      }
      expect(find.text(shown), findsNothing, reason: '${from.id} $shown');
      expect(
        find.byType(TopBarStrip),
        identical(to, stripTokens) ? findsOneWidget : findsNothing,
      );
      // Nothing of the old menu still takes the pointer or the keyboard.
      expect(
        _regions(tester).where((label) => label.contains('menu')),
        isEmpty,
        reason: '${from.id} $shown',
      );
      // The new shape works at once.
      await _tap(
        tester,
        identical(to, stripTokens)
            ? _part(StripPart.clock)
            : find.byKey(const ValueKey('system-bar-clock-button')),
      );
      expect(bar.calls.last, 'dashboard');
      await tester.pumpWidget(const SizedBox());
      await settleSurface(tester);
    }
  });

  testWidgets('a menu opens in the theme\'s quick time and leaves in less', (
    tester,
  ) async {
    await _pumpSwitching(tester, stripTokens);
    await tester.tap(_part(StripPart.battery));
    await tester.pump();
    double scale() => tester
        .widget<Transform>(
          find
              .descendant(
                of: find.byType(StripMenu),
                matching: find.byType(Transform),
              )
              .at(1),
        )
        .transform
        .storage[0];
    expect(scale(), 0.96);
    final quick = stripTokens.motion.quick;
    await tester.pump(quick ~/ 2);
    expect(scale(), inExclusiveRange(0.98, 1));
    await tester.pump(quick ~/ 2 + const Duration(milliseconds: 1));
    expect(scale(), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(quick * 0.6 - const Duration(milliseconds: 5));
    expect(find.byType(StripMenu), findsOneWidget);
    expect(scale(), 1);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();
    expect(find.byType(StripMenu), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await settleSurface(tester);
  });

  testWidgets('an opaque theme stays opaque for a user on glass', (
    tester,
  ) async {
    final bar = await _pump(tester, transparency: ShellTransparencyMode.glass);
    await _tap(tester, _part(StripPart.battery));
    expect(tester.takeException(), isNull);
    expect(find.byType(BackdropFilter), findsNothing);
    await _tap(tester, find.text('Power settings'));
    expect(bar.calls, ['power settings']);
    await settleSurface(tester);
  });

  testWidgets('on a bar too short for it the track is in More', (tester) async {
    final bar = await _pump(
      tester,
      width: 300,
      textScale: 1.3,
      fixture: BarFixture(now: DateTime(2026, 12, 18, 22, 49)),
    );
    expect(_part(StripPart.media), findsNothing);
    await _tap(tester, _part(StripPart.more));
    await _tap(tester, find.text('Next track'));
    expect(bar.calls, ['next']);
    expect(find.byType(StripMenu), findsOneWidget);
    await settleSurface(tester);
  });

  testWidgets('an app that quits takes its open tray menu along', (
    tester,
  ) async {
    final bar = await _pump(tester);
    await _tap(tester, _tray(0));
    expect(find.text('Open Signal'), findsOneWidget);
    ProviderScope.containerOf(tester.element(find.byType(TopBarStrip)))
        .read(bar.tray.notifier)
        .put([barTrayItem(1)]);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Open Signal'), findsNothing);
    await settleSurface(tester);
  });
}

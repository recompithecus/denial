// The top bar as a line with the shell's own tray: an app's menu hangs from its
// icon, or from its row in More, and what plugins mark as on is shown.
import 'package:denial_desktop/src/desktop/system_tray_module.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_top_bar/denial_top_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/surface_scenes.dart';
import 'support/top_bar_scene.dart';

Finder _part(String name) => find.byKey(ValueKey<String>('system-bar-$name'));
Finder _tray(int index) => find.byKey(systemTrayItemButtonKey('tray$index'));

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<BarFixture> _pump(
  WidgetTester tester, {
  double width = 1280,
  ShellTransparencyMode transparency = ShellTransparencyMode.off,
}) async {
  final bar = BarFixture();
  await pumpSurface(
    tester,
    topBarScene(() => bar, marks: barMarks),
    Size(width, 600),
    lineTokens,
    transparency: transparency,
  );
  return bar;
}

/// A bar whose theme the test changes.
class _Switching extends StatefulWidget {
  const _Switching(this.fixture);
  final BarFixture fixture;

  @override
  State<_Switching> createState() => _SwitchingState();
}

class _SwitchingState extends State<_Switching> {
  ShellDesignTokens tokens = lineTokens;

  void use(ShellDesignTokens next) => setState(() => tokens = next);

  @override
  Widget build(BuildContext context) => ShellTheme(
    data: surfaceTheme(tokens),
    child: BarOnWallpaper(fixture: widget.fixture, marks: barMarks),
  );
}

void main() {
  testWidgets('an app opens its named menu under its icon', (tester) async {
    final bar = await _pump(tester);
    await _tap(tester, _tray(0));
    expect(find.text('Signal'), findsOneWidget);
    final entry = tester.getRect(find.text('Open Signal'));
    expect(entry.top, greaterThan(33));
    expect(entry.left, greaterThan(tester.getRect(_tray(0)).left));
    await _tap(tester, find.text('Open Signal'));
    expect(bar.calls, ['tray Signal entry 1']);
    await settleSurface(tester);
  });

  testWidgets('and beside its row in More', (tester) async {
    final bar = await _pump(tester, width: 540);
    expect(_tray(0), findsNothing);
    await _tap(tester, _part('more'));
    for (final name in ['Signal', 'Syncthing', '1Password']) {
      expect(find.text(name), findsOneWidget);
    }
    // The plugins' marks stay on the bar, as glyphs.
    for (final mark in ['Silent mode', 'Caffeine']) {
      expect(_part('mark-$mark'), findsOneWidget);
      expect(find.text(mark), findsNothing);
    }
    await _tap(tester, _tray(2));
    await _tap(tester, find.text('Open 1Password'));
    expect(bar.calls, ['tray 1Password entry 1']);
    expect(tester.takeException(), isNull);
    await settleSurface(tester);
  });

  testWidgets('one menu at a time, the tray\'s included', (tester) async {
    await _pump(tester);
    await _tap(tester, _part('media'));
    expect(find.text('Next track'), findsOneWidget);
    await _tap(tester, _tray(0));
    expect(find.text('Next track'), findsNothing);
    expect(find.text('Open Signal'), findsOneWidget);
    await _tap(tester, _part('media'));
    expect(find.text('Open Signal'), findsNothing);
    await tester.tapAt(const Offset(300, 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Next track'), findsNothing);
    await settleSurface(tester);
  });

  testWidgets('a plugin\'s mark shows in the accent, and says its name', (
    tester,
  ) async {
    await _pump(tester);
    final context = tester.element(_part('mark-Silent mode'));
    final icon = tester.widget<Icon>(
      find.descendant(
        of: _part('mark-Silent mode'),
        matching: find.byType(Icon),
      ),
    );
    expect(icon.color, ShellTheme.of(context).accentInk);
    // Its words beside it, and in the menu a click opens.
    expect(find.text('Silent mode'), findsOneWidget);
    await _tap(tester, _part('mark-Silent mode'));
    expect(find.text('Silent mode'), findsNWidgets(2));
    await settleSurface(tester);
  });

  testWidgets('the keyboard reaches an app', (tester) async {
    final bar = await _pump(tester);
    for (var i = 0; i < 30; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus != null &&
          find
              .ancestor(of: find.byWidget(focus.widget), matching: _tray(0))
              .evaluate()
              .isNotEmpty) {
        break;
      }
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Open Signal'), findsOneWidget);
    expect(bar.calls, isEmpty);
    await settleSurface(tester);
  });

  testWidgets('an app that quits takes its open menu along', (tester) async {
    final bar = await _pump(tester);
    await _tap(tester, _tray(0));
    ProviderScope.containerOf(tester.element(find.byType(DesktopSystemBar)))
        .read(bar.tray.notifier)
        .put([barTrayItem(1)]);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Open Signal'), findsNothing);
    await settleSurface(tester);
  });

  testWidgets('the shape changes live, whatever menu is open', (tester) async {
    for (final (item, shown) in [
      (_part('media'), 'Next track'),
      (_tray(0), 'Open Signal'),
    ]) {
      final fixture = BarFixture();
      await pumpSurface(
        tester,
        (
          name: 'switching',
          overrides: () => const [],
          build: (_, _) => _Switching(fixture),
          then: null,
        ),
        const Size(1600, 600),
        lineTokens,
      );
      final state = tester.state<_SwitchingState>(find.byType(_Switching));
      await _tap(tester, item);
      expect(find.text(shown), findsOneWidget);
      state.use(ShellDesignTokens.denial);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: shown);
      }
      expect(find.text(shown), findsNothing);
      expect(
        ProviderScope.containerOf(tester.element(find.byType(DesktopSystemBar)))
            .read(shellInteractionRegistryProvider)
            .surfaces
            .values
            .where((surface) => surface.debugLabel.contains('menu')),
        isEmpty,
      );
      state.use(lineTokens);
      await tester.pump();
      await _tap(tester, _part('clock-button'));
      expect(fixture.calls.last, 'dashboard');
      await tester.pumpWidget(const SizedBox());
      await settleSurface(tester);
    }
  });

  testWidgets('an opaque theme stays opaque for a user on glass', (
    tester,
  ) async {
    await _pump(tester, transparency: ShellTransparencyMode.glass);
    await _tap(tester, _part('media'));
    expect(tester.takeException(), isNull);
    expect(find.byType(BackdropFilter), findsNothing);
    await settleSurface(tester);
  });
}

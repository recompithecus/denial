import 'package:denial_desktop/src/widgets/shade/liquid_bar_steps.dart';
import 'package:denial_desktop/src/widgets/shade/liquid_range_bar.dart';
import 'package:denial_desktop/src/widgets/shade/plugin_quick_tile.dart';
import 'package:denial_desktop/src/widgets/shade/shade_reference_geometry.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Tile
    implements ShellQuickTile, ShellQuickTileRange, ShellQuickTilePanel {
  final writes = <int>[];
  int? step = 2;
  bool enabled = true;

  @override
  String get id => 'test.range';
  @override
  int get stepCount => 5;
  @override
  int? watchStep(WidgetRef ref) => step;
  @override
  void setStep(WidgetRef ref, int step) => writes.add(step);
  @override
  void activate(WidgetRef ref) => fail('A range does not toggle');
  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) => QuickTileState(
    icon: const IconData(0xe1b0),
    title: 'Level',
    enabled: enabled,
  );
  @override
  String panelTitle(BuildContext context) => 'Levels';
  @override
  Widget buildPanel(BuildContext context, {required VoidCallback close}) =>
      Column(
        children: [
          const SizedBox(height: 1000),
          GestureDetector(onTap: close, child: const Text('Done')),
        ],
      );
}

class _Haptics implements HapticsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Widget _host(_Tile tile, {double height = 200, double scale = 1}) => _shell(
  ShadeReferenceGeometry(
    scale: scale,
    columns: false,
    child: SizedBox(
      width: 80,
      height: height,
      child: Consumer(
        builder: (context, ref, _) =>
            pluginQuickTile(context, ref, tile)!.child,
      ),
    ),
  ),
);

Widget _shell(Widget bar) => ProviderScope(
  overrides: [hapticsServiceProvider.overrideWithValue(_Haptics())],
  child: DenialLocalizationScope(
    locale: const Locale('en'),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: ShellTheme(
        data: const ShellThemeData(panelOpacity: 1),
        child: ShellPopupHost(child: Center(child: bar)),
      ),
    ),
  ),
);

void main() {
  final bar = find.byType(LiquidRangeBar);
  testWidgets('tap selects a stop, drag moves relative to that stop', (
    tester,
  ) async {
    final tile = _Tile();
    await tester.pumpWidget(_host(tile));
    final control = tester.widget<LiquidRangeBar>(bar);
    // 44 of 200 for the first step, 39 for each of the others.
    expect(control.value, closeTo(0.61, 1e-9));
    for (var i = 0; i < 5; i++) {
      final level = control.steps!.fill(i);
      expect(control.readout!(level), '${i + 1}');
      await tester.tapAt(
        tester.getTopLeft(bar) + Offset(40, 200 * (1 - level) + 1),
      );
      await tester.pump();
    }
    expect(tile.writes, [0, 1, 2, 3, 4]);
    await tester.dragFrom(tester.getCenter(bar), const Offset(0, 41));
    await tester.pump();
    expect(tile.writes, [0, 1, 2, 3, 4, 3]);
  });

  test('the icon is in the middle of the first step', () {
    for (final (iconScale, height, heights) in [
      // A phone's tile.
      (1.25, 138.0, [44.0, 67.5, 91.0, 114.5, 138.0]),
      // A small screen draws the icon larger in its own units.
      (1.5, 138.0, [46.0, 69.0, 92.0, 115.0, 138.0]),
      // Too low for the rule: equal steps.
      (1.25, 80.0, [16.0, 32.0, 48.0, 64.0, 80.0]),
    ]) {
      final steps = LiquidBarSteps.aroundIcon(
        5,
        height: height,
        iconInset: LiquidRangeBar.iconInset(iconScale),
      );
      for (var i = 0; i < 5; i++) {
        expect(steps.fill(i) * height, closeTo(heights[i], 1e-9));
        expect(steps.index(steps.fill(i)), i);
      }
      expect(steps.fill(4), 1);
      expect(steps.index(0), 0);
    }
  });

  testWidgets('a tap on a tick gives that step at every size', (tester) async {
    for (final (height, scale) in [(138.0, 1.0), (138.0, 0.8), (72.0, 1.0)]) {
      final tile = _Tile();
      await tester.pumpWidget(_host(tile, height: height, scale: scale));
      final steps = tester.widget<LiquidRangeBar>(bar).steps!;
      for (var i = 0; i < 5; i++) {
        final y = (height * (1 - steps.fill(i))).clamp(4.0, height);
        await tester.tapAt(tester.getTopLeft(bar) + Offset(40, y));
        await tester.pump();
      }
      expect(tile.writes, [0, 1, 2, 3, 4], reason: '$height at $scale');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a bar without steps keeps any level and has no ticks', (
    tester,
  ) async {
    final levels = <double>[];
    await tester.pumpWidget(
      _shell(
        SizedBox(
          width: 80,
          height: 172,
          child: LiquidRangeBar(
            icon: const IconData(0xe1b0),
            iconScale: 1.25,
            value: 0.5,
            trackColor: const Color(0xff222222),
            onChanged: levels.add,
            onChangeEnd: (_) {},
          ),
        ),
      ),
    );
    final paint = find.descendant(of: bar, matching: find.byType(CustomPaint));
    expect(paint, paints..rect(rect: const Rect.fromLTRB(0, 86, 80, 172)));
    expect(paint, isNot(paints..line()));
    for (final y in [150.0, 129.0, 43.0]) {
      await tester.tapAt(tester.getTopLeft(bar) + Offset(40, y));
      await tester.pump();
    }
    expect(levels, [
      for (final y in [150.0, 129.0, 43.0]) closeTo(1 - y / 172, 1e-9),
    ]);
  });

  testWidgets('hold opens scrollable plugin content without changing level', (
    tester,
  ) async {
    final tile = _Tile();
    await tester.pumpWidget(_host(tile));
    await tester.longPress(bar);
    await tester.pumpAndSettle();
    expect(tile.writes, isEmpty);
    expect(find.text('Levels'), findsOneWidget);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Levels'), findsNothing);
  });

  testWidgets('disabled and loading ranges ignore changes', (tester) async {
    for (final tile in [_Tile()..enabled = false, _Tile()..step = null]) {
      await tester.pumpWidget(_host(tile));
      await tester.tap(bar, warnIfMissed: false);
      await tester.drag(bar, const Offset(0, 50), warnIfMissed: false);
      expect(tile.writes, isEmpty);
    }
  });
}

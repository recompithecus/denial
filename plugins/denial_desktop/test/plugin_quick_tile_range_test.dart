import 'package:denial_desktop/src/widgets/shade/liquid_range_bar.dart';
import 'package:denial_desktop/src/widgets/shade/plugin_quick_tile_detail.dart';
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

Widget _host(_Tile tile) => ProviderScope(
  overrides: [hapticsServiceProvider.overrideWithValue(_Haptics())],
  child: DenialLocalizationScope(
    locale: const Locale('en'),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: ShellTheme(
        data: const ShellThemeData(panelOpacity: 1),
        child: ShellPopupHost(
          child: Center(
            child: SizedBox(
              width: 80,
              height: 200,
              child: Consumer(
                builder: (context, ref, _) =>
                    pluginQuickTile(tile, tile.watch(context, ref), ref),
              ),
            ),
          ),
        ),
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
    expect(control.value, 0.6);
    for (var i = 0; i < 5; i++) {
      final level = (i + 1) / 5;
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

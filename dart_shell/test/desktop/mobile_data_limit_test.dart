import 'package:denial_desktop/src/widgets/connectivity/mobile_data_tile.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// No real modem or divergence is reached: the fakes write down each call.
class _Modem implements MobileNetworkService {
  _Modem(this.calls);

  final List<String> calls;

  @override
  Future<void> setEnabled(bool enabled) async =>
      calls.add('SetEnabled $enabled');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Divergence implements DataUsageService {
  _Divergence(this.calls);

  final List<String> calls;

  @override
  Future<void> addToLimit(int bytes) async => calls.add('AddToLimit $bytes');

  @override
  Future<void> overrideCycle() async => calls.add('OverrideCycle');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<List<String>> _tapTile(
  WidgetTester tester,
  DataUsageState state, {
  required bool dataOn,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 915);
  addTearDown(tester.view.reset);
  final calls = <String>[];
  // An opaque panel: the shade's blur needs Denial's own engine.
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mobileNetworkServiceProvider.overrideWithValue(_Modem(calls)),
        dataUsageServiceProvider.overrideWithValue(_Divergence(calls)),
        mobileNetworkProvider.overrideWith(
          (ref) => Stream.value(
            MobileNetworkSnapshot(
              modemPath: '/org/dmail',
              managerAvailable: true,
              hardwareEnabled: true,
              registered: true,
              enabled: dataOn,
              connected: dataOn,
              operatorName: 'T-Mobile',
            ),
          ),
        ),
        dataUsageProvider.overrideWith(
          (ref) => Stream.value(
            DataUsageSnapshot(
              available: true,
              total: 10000000000,
              limitBytes: 10000000000,
              state: state,
              cycleEnd: DateTime(2027),
            ),
          ),
        ),
      ],
      child: MediaQuery(
        data: const MediaQueryData(size: Size(412, 915)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Localizations(
            locale: const Locale('en'),
            delegates: AppLocalizations.localizationsDelegates,
            child: const ShellTheme(
              data: ShellThemeData(panelOpacity: 1),
              child: ShellPopupHost(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 170,
                    height: 62,
                    child: MobileDataTile(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  await tester.tap(find.byType(MobileDataTile));
  await _settle(tester);
  return calls;
}

// The liquid in a lit tile may never come to rest, so no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 40; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// A tile draws its label once dry and once under the liquid.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable().first);
  await _settle(tester);
  expect(find.text('Mobile data is off'), findsNothing);
}

void main() {
  testWidgets('a tap after the cut-off asks and changes nothing', (
    tester,
  ) async {
    final calls = await _tapTile(tester, DataUsageState.cut, dataOn: false);
    expect(find.text('Mobile data is off'), findsOneWidget);
    expect(
      find.text('You reached your 10 GB limit. Wi‑Fi and texts still work.'),
      findsOneWidget,
    );
    expect(calls, isEmpty);
    await _choose(tester, 'Leave it off');
    expect(calls, isEmpty);
  });

  // divergence has not seen the link go down yet, so it would not turn data
  // on again by itself.
  for (final (label, call) in [
    ('Add 1 GB', 'AddToLimit 1000000000'),
    ('No limit until Jan 1', 'OverrideCycle'),
  ]) {
    testWidgets('reached with data off asks too: $label', (tester) async {
      final calls = await _tapTile(
        tester,
        DataUsageState.reached,
        dataOn: false,
      );
      expect(find.text('Mobile data is off'), findsOneWidget);
      expect(calls, isEmpty);
      await _choose(tester, label);
      expect(calls, [call, 'SetEnabled true']);
    });
  }

  testWidgets('Add 1 GB raises the limit', (tester) async {
    final calls = await _tapTile(tester, DataUsageState.cut, dataOn: false);
    await _choose(tester, 'Add 1 GB');
    expect(calls, ['AddToLimit 1000000000']);
  });

  testWidgets('No limit until Jan 1 lifts the limit', (tester) async {
    final calls = await _tapTile(tester, DataUsageState.cut, dataOn: false);
    await _choose(tester, 'No limit until Jan 1');
    expect(calls, ['OverrideCycle']);
  });

  for (final (state, dataOn) in [
    (DataUsageState.ok, true),
    (DataUsageState.ok, false),
    (DataUsageState.warning, true),
    (DataUsageState.cut, true),
    (DataUsageState.reached, true),
    (DataUsageState.overridden, true),
    (DataUsageState.overridden, false),
  ]) {
    testWidgets('${state.name}, data ${dataOn ? 'on' : 'off'}: no question', (
      tester,
    ) async {
      final calls = await _tapTile(tester, state, dataOn: dataOn);
      expect(find.text('Mobile data is off'), findsNothing);
      expect(calls, ['SetEnabled ${!dataOn}']);
    });
  }
}

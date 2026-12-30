import 'dart:async';

import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_desktop/src/widgets/connectivity/data_saver.dart';
import 'package:denial_desktop/src/widgets/shade/plugin_status_marks.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// No real netgate is reached.
class _Netgate implements DataSaverService {
  _Netgate(this.initial);

  final bool? initial;
  final List<bool> calls = [];
  final _states = StreamController<bool?>.broadcast();
  bool allowed = true;

  @override
  Stream<bool?> get states => _states.stream;

  @override
  Future<void> start() async {
    // As the real one: the answer comes after the first listener.
    await null;
    _states.add(initial);
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    calls.add(enabled);
    if (!allowed) throw StateError('refused');
    _states.add(enabled);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The tile as the grid places it, and the marks of the status bar.
Future<void> _pump(WidgetTester tester, _Netgate netgate) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dataSaverServiceProvider.overrideWithValue(netgate),
        statusMarksProvider.overrideWithValue(const [DataSaverStatusMark()]),
      ],
      child: MediaQuery(
        data: const MediaQueryData(size: Size(412, 915)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Localizations(
            locale: const Locale('en'),
            delegates: AppLocalizations.localizationsDelegates,
            child: Column(
              children: [
                const PluginStatusMarks(),
                Consumer(
                  builder: (_, ref, _) => ref.watch(dataSaverAvailableProvider)
                      ? const SizedBox.square(
                          dimension: 80,
                          child: DataSaverTile(),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

// The liquid in a lit tile may never come to rest, so no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 40; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Finder get _mark => find.byKey(const ValueKey('denial_desktop.dataSaver'));

bool _lit(WidgetTester tester) =>
    tester.widget<QuickTile>(find.byType(QuickTile)).active;

void main() {
  testWidgets('without netgate there is no tile and no mark', (tester) async {
    await _pump(tester, _Netgate(null));
    expect(find.byType(DataSaverTile), findsNothing);
    expect(_mark, findsNothing);
  });

  testWidgets('a tap turns it on, with its mark, and off', (tester) async {
    final netgate = _Netgate(false);
    await _pump(tester, netgate);
    expect(_lit(tester), isFalse);
    expect(_mark, findsNothing);

    await tester.tap(find.byType(DataSaverTile));
    await _settle(tester);
    expect(_lit(tester), isTrue);
    expect(_mark, findsOneWidget);

    await tester.tap(find.byType(DataSaverTile));
    await _settle(tester);
    expect(netgate.calls, [true, false]);
    expect(_lit(tester), isFalse);
    expect(_mark, findsNothing);
  });

  testWidgets('refused, it keeps showing what netgate said', (tester) async {
    final netgate = _Netgate(false)..allowed = false;
    await _pump(tester, netgate);
    await tester.tap(find.byType(DataSaverTile));
    await _settle(tester);
    expect(netgate.calls, [true]);
    expect(_lit(tester), isFalse);
    expect(tester.widget<QuickTile>(find.byType(QuickTile)).enabled, isTrue);
  });
}

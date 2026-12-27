// The load under a recents card under each theme. Denial's goldens were
// drawn on local/recents-load-strip's base (c269bc62), before recents read
// the theme, so Denial's panel must stay exactly as it was. The strip is
// checked under a theme that asks for it (recentsStripTokens); a theme
// package draws its own goldens. Test font, so the goldens are the same on
// every host.
//
// To redraw after a deliberate change: flutter test --update-goldens
// test/widgets/recents_load_strip_test.dart
import 'package:denial_desktop/src/state/input_deck.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/recents_stats_action.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/overview/recents_stats_panel.dart';
import 'package:denial_desktop/src/widgets/overview/recents_system_stats.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/recents_deck_scene.dart';

class _Recents implements ApplicationRecentsStore {
  @override
  Future<List<String>> readEntries() async => const [];
  @override
  Future<void> saveEntries(List<String> entries) async {}
}

/// Asama's load, read on 21 Dec 2026 07:00, and a busy, hot one whose GPU
/// share cannot be read.
const _calm = RecentsStatsSample(
  ramUsedBytes: 6266105856,
  ramTotalBytes: 23928942592,
  cpuTotalUsage: 0.187,
  cpuPerCoreUsage: [0.413, 0.264, 0.132, 0.126, 0.148, 0.123, 0.146, 0.158],
  cpuCoreCount: 8,
  gpuUsage: 0.269,
  gpuFreqHz: 282000000,
  gpuMaxFreqHz: 1200000000,
  cpuTempC: 48.6,
  gpuTempC: 43.6,
  batteryTempC: 36,
);
const _hot = RecentsStatsSample(
  ramUsedBytes: 22500000000,
  ramTotalBytes: 23928942592,
  cpuTotalUsage: 0.94,
  cpuPerCoreUsage: [0.95, 0.91, 0.97, 0.88, 0.93, 0.9, 0.96, 0.92],
  cpuCoreCount: 8,
  gpuUsage: null,
  gpuFreqHz: 1200000000,
  gpuMaxFreqHz: 1200000000,
  cpuTempC: 84.3,
  gpuTempC: 79.6,
  batteryTempC: 41,
);

/// Simon's settings on asama: accent, roundness 1.2, transparency off.
ShellThemeData _theme(ShellDesignTokens tokens) => ShellThemeData(
  accent: const Color(0xffd0bcff),
  cornerRadiusScale: 1.2,
  windowCornerRadiusScale: 0.5,
  transparencyMode: ShellTransparencyMode.off,
  panelOpacity: 0.5,
  cardOpacity: 0.4421052631578947,
  tokens: tokens,
);

/// Asama's screen, upright and turned, and the slot the deck gives the load
/// under the card on it.
const _sides = [
  ('portrait', Size(540, 1195), Size(540, 172)),
  ('landscape', Size(1195, 540), Size(1195, 76)),
];

Future<void> _pump(
  WidgetTester tester,
  ShellDesignTokens theme,
  RecentsStatsSample sample, {
  required Size screen,
  required Size slot,
  String? action,
}) async {
  tester.view.physicalSize = slot;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const desktop = DesktopApp(
    id: 'org.denialwm.Tasks.desktop',
    name: 'Tasks',
    exec: 'tasks',
    desktopPath: '/usr/share/applications/org.denialwm.Tasks.desktop',
    categories: [],
  );
  final shellTheme = _theme(theme);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        denialBridgeProvider.overrideWithValue(DenialBridge()),
        phoneDeskProvider.overrideWithValue(null),
        effectiveShellPresentationProvider.overrideWithValue(
          ReferenceShellProfile.mobile,
        ),
        referenceShellProfileProvider.overrideWithValue(
          ReferenceShellProfile.mobile,
        ),
        inputDeckProvider.overrideWithBuild(
          (_, _) => const InputDeckSnapshot(),
        ),
        shellControllerProvider.overrideWithBuild(
          (_, _) => ShellState.initial(),
        ),
        applicationRecentsStoreProvider.overrideWithValue(_Recents()),
        shellSettingsProvider.overrideWithBuild(
          (_, _) => ShellSettings.fromJson({
            'plugins': {recentsStatsOption: ?action},
          }),
        ),
        homeGridControllerProvider.overrideWithBuild(
          (_, _) => HomeGridState(slots: [HomeGridItem.app(desktop)]),
        ),
      ],
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ShellTheme(
          data: shellTheme,
          child: MediaQuery(
            data: MediaQueryData(size: screen, disableAnimations: true),
            child: DefaultTextStyle(
              style: shellTheme.text.base,
              child: Align(
                alignment: Alignment.topLeft,
                child: RepaintBoundary(
                  key: const ValueKey('load'),
                  child: ColoredBox(
                    color: const Color(0xff000000),
                    child: SizedBox.fromSize(
                      size: slot,
                      child: RecentsStatsPanel(
                        active: true,
                        availableWidth: slot.width,
                        availableHeight: slot.height,
                        sessionBuilder: (onStats) => RecentsStatsSession(
                          onStats: onStats,
                          sampleOverride: () async => sample,
                          warmUpDelay: Duration.zero,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Finder _text(String s) => find.text(s, findRichText: true);

void main() {
  for (final theme in [ShellDesignTokens.denial]) {
    for (final (name, sample) in [('calm', _calm), ('hot', _hot)]) {
      for (final (side, screen, slot) in _sides) {
        testWidgets('${theme.id}-load-$name-$side', (tester) async {
          await _pump(tester, theme, sample, screen: screen, slot: slot);
          await expectLater(
            find.byKey(const ValueKey('load')),
            matchesGoldenFile(
              'goldens/recents/${theme.id}-load-$name-$side.png',
            ),
          );
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }

  testWidgets('the strip shows one value each', (tester) async {
    final (_, screen, slot) = _sides.first;
    await _pump(tester, recentsStripTokens, _calm, screen: screen, slot: slot);
    expect(_text('CPU 19%'), findsOneWidget);
    expect(_text('GPU 27%'), findsOneWidget);
    expect(_text('RAM 6.3 GB'), findsOneWidget);
    expect(_text('Temp 49 °C'), findsOneWidget);
    expect(find.byType(Icon), findsOneWidget, reason: 'the chevron');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('busy and hot: the GPU clock, red only past the bad point', (
    tester,
  ) async {
    final (_, screen, slot) = _sides.first;
    await _pump(tester, recentsStripTokens, _hot, screen: screen, slot: slot);
    expect(_text('GPU 1.20 GHz'), findsOneWidget);
    Color? ink(String value) {
      final rich = tester.widget<RichText>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().endsWith(value),
        ),
      );
      Color? color;
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.text == value) color = span.style?.color;
        return color == null;
      });
      return color;
    }

    const bad = Color(0xffd2453b);
    expect(ink('94%'), bad);
    expect(ink('22.5 GB'), bad);
    expect(ink('84 °C'), bad);
    expect(ink('1.20 GHz'), isNot(bad));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('no chevron when the setting names no app', (tester) async {
    final (_, screen, slot) = _sides.first;
    await _pump(
      tester,
      recentsStripTokens,
      _calm,
      screen: screen,
      slot: slot,
      action: 'none',
    );
    expect(_text('CPU 19%'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a narrow screen takes two rows of two', (tester) async {
    await _pump(
      tester,
      recentsStripTokens,
      _calm,
      screen: const Size(360, 800),
      slot: const Size(360, 172),
    );
    final cpu = tester.getTopLeft(_text('CPU 19%'));
    final gpu = tester.getTopLeft(_text('GPU 27%'));
    final ram = tester.getTopLeft(_text('RAM 6.3 GB'));
    expect(gpu.dy, cpu.dy);
    expect(ram.dy, greaterThan(cpu.dy));
    expect(ram.dx, cpu.dx);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

// Recents open on a phone, as AppDeckLayer draws it: three apps, the newest
// in the middle, the load under its card. The apps are in-bundle ones that
// draw a flat surface: a test has no compositor textures.
import 'package:denial_desktop/src/state/app_deck.dart';
import 'package:denial_desktop/src/state/input_deck.dart';
import 'package:denial_desktop/src/state/mobile_split_state.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/state/status_bar_height.dart';
import 'package:denial_desktop/src/widgets/overview/app_deck_layer.dart';
import 'package:denial_desktop/src/widgets/overview/recents_stats_panel.dart';
import 'package:denial_desktop/src/widgets/overview/recents_system_stats.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The scene's root, for a golden or a picture.
const recentsDeckBoard = ValueKey('recents-deck');

/// Asama's screen in logical pixels, upright and turned.
const recentsUpright = Size(540, 1195);
const recentsTurned = Size(1195, 540);

/// A theme that asks recents for the load as a strip of numbers, the card
/// fitted so its name clears the status bar, new samples written at once,
/// and the name in the theme's title step; on a 22 lp touch unit.
const recentsStripTokens = ShellDesignTokens(
  id: 'recents-strip',
  space: ShellSpaceScale(touchUnit: 22, pointerUnit: 12),
  recents: ShellRecentsTokens(
    load: ShellRecentsLoad.strip,
    cardLabel: null,
    cardFitsRoom: true,
    sampleBlend: Duration.zero,
  ),
);

/// Asama's load, read on 21 Dec 2026 07:00.
const recentsCalmSample = RecentsStatsSample(
  ramUsedBytes: 6266105856,
  ramTotalBytes: 23928942592,
  cpuTotalUsage: 0.13,
  cpuPerCoreUsage: [0.413, 0.264, 0.132, 0.126, 0.148, 0.123, 0.146, 0.158],
  cpuCoreCount: 8,
  gpuUsage: 0.19,
  gpuFreqHz: 282000000,
  gpuMaxFreqHz: 1200000000,
  cpuTempC: 48.2,
  gpuTempC: 43.6,
  batteryTempC: 36,
);

class _Recents implements ApplicationRecentsStore {
  @override
  Future<List<String>> readEntries() async => const [];
  @override
  Future<void> saveEntries(List<String> entries) async {}
}

DenialWindow _window(int id, String appId, Size screen) => DenialWindow(
  objectId: id,
  objectKind: 'xdg',
  surfaceId: id + 10,
  windowId: id + 20,
  textureId: id + 30,
  title: appId,
  appId: appId,
  width: screen.width.round(),
  height: screen.height.round(),
  surfaceX: 0,
  surfaceY: 0,
  surfaceWidth: screen.width,
  surfaceHeight: screen.height,
  textureSourceX: 0,
  textureSourceY: 0,
  textureSourceWidth: screen.width,
  textureSourceHeight: screen.height,
  geometryX: 0,
  geometryY: 0,
  geometryWidth: screen.width,
  geometryHeight: screen.height,
  monitorId: 1,
  transform: 0,
  scale120: 120,
  contentKind: DenialWindowContentKind.localFlutter,
);

DesktopApp _app(String id, String name) => DesktopApp(
  id: '$id.desktop',
  name: name,
  exec: id,
  desktopPath: '/usr/share/applications/$id.desktop',
  categories: const [],
);

/// Simon's settings on asama: accent, roundness 1.2, transparency off.
ShellThemeData recentsTheme(ShellDesignTokens tokens) => ShellThemeData(
  accent: const Color(0xffd0bcff),
  cornerRadiusScale: 1.2,
  windowCornerRadiusScale: 0.5,
  transparencyMode: ShellTransparencyMode.off,
  panelOpacity: 0.5,
  cardOpacity: 0.4421052631578947,
  tokens: tokens,
);

/// Pumps recents fully open on [screen] under [theme] with [sample] as the
/// load, and returns its deck. [face] names the UI face for a picture.
Future<AppDeck> pumpRecentsDeck(
  WidgetTester tester, {
  required ShellDesignTokens theme,
  required Size screen,
  RecentsStatsSample sample = recentsCalmSample,
  String? face,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const names = ['Settings', 'Tasks', 'Forgerie'];
  final local = [
    for (final name in names)
      LocalFlutterApplication(
        id: 'org.example.$name',
        title: name,
        icon: const IconData(0xe8b8, fontFamily: 'MaterialIcons'),
        builder: (_, _) => const ColoredBox(color: Color(0xff16181f)),
      ),
  ];
  final windows = [
    for (final (i, app) in local.indexed) _window(i + 1, app.id, screen),
  ];
  final tasks = _app('org.denialwm.Tasks', 'Tasks');
  RecentsStatsPanel.debugSessionBuilder = (onStats) => RecentsStatsSession(
    onStats: onStats,
    sampleOverride: () async => sample,
    warmUpDelay: Duration.zero,
  );
  addTearDown(() => RecentsStatsPanel.debugSessionBuilder = null);
  final deck = AppDeck();
  addTearDown(deck.dispose);
  final shellTheme = recentsTheme(theme);
  var base = shellTheme.text.base;
  if (face != null) base = base.copyWith(fontFamily: face);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        denialBridgeProvider.overrideWithValue(DenialBridge()),
        phoneDeskProvider.overrideWithValue(null),
        statusBarHeightProvider.overrideWithValue(const StatusBarHeight()),
        effectiveShellPresentationProvider.overrideWithValue(
          ReferenceShellProfile.mobile,
        ),
        referenceShellProfileProvider.overrideWithValue(
          ReferenceShellProfile.mobile,
        ),
        inputDeckProvider.overrideWithBuild(
          (_, _) => const InputDeckSnapshot(),
        ),
        localFlutterApplicationsProvider.overrideWithValue(local),
        applicationRecentsStoreProvider.overrideWithValue(_Recents()),
        shellSettingsProvider.overrideWithBuild(
          (_, _) => ShellSettings.fromJson(const {'plugins': {}}),
        ),
        homeGridControllerProvider.overrideWithBuild(
          (_, _) => HomeGridState(slots: [HomeGridItem.app(tasks)]),
        ),
      ],
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ShellTheme(
          data: shellTheme,
          child: MediaQuery(
            data: MediaQueryData(size: screen, disableAnimations: true),
            child: DefaultTextStyle(
              style: base,
              child: RepaintBoundary(
                key: recentsDeckBoard,
                child: ColoredBox(
                  color: const Color(0xff000000),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AppDeckLayer(
                        deck: deck,
                        cards: [
                          for (final window in windows)
                            MobileDeckCard.single(window),
                        ],
                        recents: true,
                        homeIconSize: 85,
                        showSystemStats: true,
                        onPresentationChanged: (_) {},
                        onCloseRecents: () {},
                        onLeaveCard: (_) {},
                        onDismissCard: (_) {},
                        onOpenCard: (_, {tappedWindow}) {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  deck.arrange([for (final w in windows) w.objectId], rowAt: 1);
  deck.open.jump(1);
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }
  return deck;
}

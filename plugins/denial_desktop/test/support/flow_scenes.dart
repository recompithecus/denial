// What lies in flow: rows, buttons, tiles, levels and fields, with something
// of each on, chosen, focused or running, as scenes for pumpSurface.
import 'package:denial_desktop/src/desktop/desktop_app_volume_manager.dart';
import 'package:denial_desktop/src/desktop/desktop_dashboard_bluetooth.dart';
import 'package:denial_desktop/src/desktop/desktop_dashboard_controls.dart';
import 'package:denial_desktop/src/desktop/desktop_dashboard_power_modes.dart';
import 'package:denial_desktop/src/features/setup/first_user_account.dart';
import 'package:denial_desktop/src/features/setup/first_user_setup_layer.dart';
import 'package:denial_desktop/src/state/clipboard_tray.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/clipboard_tray_layer.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart'
    show MobileMediaCard;
import 'package:denial_desktop/src/widgets/notification_center.dart';
import 'package:denial_desktop/src/widgets/shade/liquid_range_bar.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desk_scenes.dart';
import 'floating_scenes.dart';
import 'pin_reach.dart';
import 'surface_scenes.dart';

class _Modes extends DesktopPowerModesController {
  @override
  DesktopPowerModesState build() => const DesktopPowerModesState(
    systemAvailable: true,
    systemProfile: PowerProfile.balanced,
    pboAvailable: false,
    pboProfile: null,
    gpuAvailable: false,
    gpuPerformancePreset: null,
    refreshing: false,
    systemChanging: false,
    pboChanging: false,
    gpuChanging: false,
  );
}

class _Clips extends ClipboardHistoryController {
  @override
  ClipboardHistoryViewState build() => ClipboardHistoryViewState(
    loading: false,
    snapshot: ClipboardHistorySnapshot(
      revision: 1,
      totalBytes: 60,
      activeId: 1,
      paused: false,
      locked: false,
      entries: [
        for (final (index, text) in [
          'The gate code is 4711',
          'Dinner at seven',
          'https://example.org/a-page',
        ].indexed)
          ClipboardHistoryEntry(
            id: index + 1,
            capturedAt: DateTime(2026, 12, 20, 9, 30 - index),
            byteLength: 20,
            width: 0,
            height: 0,
            origin: ClipboardHistoryOrigin.wayland,
            kind: ClipboardHistoryContentKind.text,
            pinned: index == 1,
            active: index == 0,
            preview: text,
            sourceAppId: 'notes',
            sourceTitle: 'Notes',
            mimeTypes: const ['text/plain'],
          ),
      ],
    ),
  );
}

late WidgetRef _ref;

Future<void> _wait(WidgetTester tester, Size size, SurfaceProps props) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// A desk's panel with [children] under each other.
Widget _panel(List<Widget> children) => ShellDensityScope(
  density: ShellDensity.pointer,
  child: Builder(
    builder: (context) => Center(
      child: Container(
        width: 420,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: context.shellTheme.panelColor(
            context.shellColors.panelBackground,
          ),
          borderRadius: BorderRadius.circular(context.shellTheme.panelRadius),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final child in children) ...[
              child,
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    ),
  ),
);

final List<({SurfaceScene scene, Size size})> flowScenes = [
  (
    size: const Size(608, 1344),
    scene: (
      name: 'setup',
      overrides: () => [firstUserHelperProvider.overrideWithValue('/helper')],
      build: (size, props) => const FirstUserSetupLayer(),
      then: _wait,
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'lock-desktop',
      overrides: () => pinScene(password: true).overrides(),
      build: (size, props) => ProviderScope(
        overrides: [
          effectiveShellPresentationProvider.overrideWithValue(
            ReferenceShellProfile.desktop,
          ),
        ],
        child: const LockScreenLayer(unlockProgress: kAlwaysDismissedAnimation),
      ),
      then: _wait,
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'notifications',
      overrides: () => surfaceScenes
          .firstWhere((scene) => scene.name == 'lock-notes')
          .overrides(),
      build: (size, props) =>
          _panel([const SizedBox(height: 560, child: NotificationCenter())]),
      then: _wait,
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'dashboard-parts',
      overrides: () => [
        desktopPowerModesProvider.overrideWith(_Modes.new),
        bluetoothProvider.overrideWith(SceneBluetooth.new),
      ],
      build: (size, props) => _panel([
        Row(
          children: [
            for (final (active, icon) in [
              (true, Icons.notifications_rounded),
              (false, Icons.settings_rounded),
            ])
              DashboardIconButton(
                semanticLabel: 'button',
                icon: icon,
                active: active,
                onTap: () {},
              ),
          ],
        ),
        const DesktopPowerModesSection(),
        const DashboardCard(child: DashboardMixer()),
        DashboardCard(
          child: SizedBox(
            height: 140,
            child: Consumer(
              builder: (context, ref, _) => DashboardBluetoothDeviceList(
                state: ref.watch(bluetoothProvider),
                onToggleConnection: (_) {},
              ),
            ),
          ),
        ),
      ]),
      then: _wait,
    ),
  ),
  (
    size: const Size(608, 700),
    scene: (
      name: 'shade-parts',
      overrides: () => const [],
      build: (size, props) => Center(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              for (final active in [true, false])
                SizedBox(
                  height: 72,
                  child: QuickTile(
                    icon: Icons.wifi_rounded,
                    title: 'Wi-Fi',
                    subtitle: 'Harbour',
                    wide: true,
                    active: active,
                    onTap: () {},
                    onDetails: () {},
                  ),
                ),
              SizedBox(
                height: 180,
                width: 72,
                child: LiquidRangeBar(
                  icon: Icons.volume_up_rounded,
                  value: 0.6,
                  trackColor: const Color(0xf6343a45),
                  onChanged: (_) {},
                  onChangeEnd: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
      then: _wait,
    ),
  ),
  (
    size: const Size(608, 500),
    scene: (
      name: 'media',
      overrides: () => const [],
      build: (size, props) => Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: MobileMediaCard(
            playback: MprisPlaybackState(
              serviceName: 'player',
              identity: 'Player',
              title: 'Weightless',
              artists: const ['Marconi Union'],
              album: 'Weightless',
              artUrl: '',
              length: const Duration(minutes: 8),
              position: const Duration(minutes: 3),
              observedAt: DateTime(2026, 12, 20, 9, 41),
              status: MprisPlaybackStatus.paused,
              canGoNext: true,
              canGoPrevious: true,
              canPlay: true,
              canPause: true,
              canSeek: true,
            ),
          ),
        ),
      ),
      then: _wait,
    ),
  ),
  (
    size: deskSize,
    scene: (
      name: 'clipboard',
      overrides: () => [clipboardHistoryProvider.overrideWith(_Clips.new)],
      build: (size, props) => Consumer(
        builder: (context, ref, _) {
          _ref = ref;
          return const Stack(
            fit: StackFit.expand,
            children: [ClipboardTrayLayer()],
          );
        },
      ),
      then: (tester, size, props) async {
        _ref.read(clipboardTrayProvider.notifier).open();
        await _wait(tester, size, props);
      },
    ),
  ),
];

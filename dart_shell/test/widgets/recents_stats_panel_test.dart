import 'dart:ui' show PointerDeviceKind;

import 'package:denial_desktop/src/state/input_deck.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/recents_stats_action.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/widgets/overview/recents_stats_action.dart';
import 'package:denial_desktop/src/widgets/overview/recents_stats_panel.dart';
import 'package:denial_desktop/src/widgets/overview/recents_system_stats.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LaunchLog extends DenialBridge {
  final requests = <(String, int?)>[];

  @override
  bool launchDesktopApplication(
    String desktopFileId,
    List<String> argv, {
    int? launchRequestId,
  }) {
    requests.add((desktopFileId, launchRequestId));
    return true;
  }
}

class _Recents implements ApplicationRecentsStore {
  List<String> entries = [];
  @override
  Future<List<String>> readEntries() async => entries;
  @override
  Future<void> saveEntries(List<String> entries) async =>
      this.entries = entries;
}

void main() {
  for (final (action, installed, kind, opens) in [
    (null, 'org.denialwm.Tasks', PointerDeviceKind.touch, true),
    (
      'org.example.Monitor',
      'org.example.Monitor',
      PointerDeviceKind.mouse,
      true,
    ),
    ('none', 'org.denialwm.Tasks', PointerDeviceKind.touch, false),
    (null, 'org.example.Monitor', PointerDeviceKind.mouse, false),
  ]) {
    testWidgets('load panel: $action with $installed installed', (
      tester,
    ) async {
      final bridge = _LaunchLog();
      final desktop = DesktopApp(
        id: '$installed.desktop',
        name: installed,
        exec: 'monitor',
        desktopPath: '/usr/share/applications/$installed.desktop',
        categories: const [],
      );
      final container = ProviderContainer(
        overrides: [
          denialBridgeProvider.overrideWithValue(bridge),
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
      );
      container.read(referenceShellProvider.notifier).openOverview();
      var scrimTapped = false;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => scrimTapped = true,
                  ),
                  RecentsStatsPanel(
                    active: true,
                    availableWidth: 400,
                    availableHeight: 120,
                    sessionBuilder: (onStats) => RecentsStatsSession(
                      onStats: onStats,
                      sampleOverride: () async => const RecentsStatsSample(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(
        tester.getCenter(find.byType(RecentsStatsAction)),
        kind: kind,
      );
      await tester.pump();
      final state = container.read(referenceShellProvider);
      expect(scrimTapped, isFalse);
      expect(state.overviewVisible, !opens);
      if (opens) {
        expect(state.launchRequest, isNotNull);
        expect(bridge.requests, [(desktop.id, state.launchRequest!.requestId)]);
      } else {
        expect(state.launchRequest, isNull);
        expect(bridge.requests, isEmpty);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      bridge.dispose();
    });
  }
}

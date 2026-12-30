import 'dart:ui' show Rect;

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/settings_pages.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/reference_shell_controller.dart';

export 'package:denial_flutter_sdk/settings_pages.dart'
    show launchDenialSettings;

/// Settings is a program of its own, `denial-settings`: the GPUI application
/// from denial-apps, which the `denial` package installs on the desktop and
/// the phones. The shell starts it and knows its windows by this name, its
/// desktop entry and Wayland application id.
const denialSettingsApplication = 'org.denialwm.Settings';

bool isDenialSettingsApplicationId(String appId) =>
    appId.trim().toLowerCase() == denialSettingsApplication.toLowerCase();

/// Opens Settings on [page], growing out of [from], in global coordinates,
/// as an app opens from its home icon. A running Settings grows out of it
/// as it is and turns to the page. Without its desktop entry, or while
/// another launch is in flight, it opens with no transition.
Future<void> launchDenialSettingsFrom(
  WidgetRef ref, {
  required String page,
  required Rect from,
}) async {
  final app = await ref
      .read(desktopAppsRepositoryProvider)
      .loadApplication(denialSettingsApplication);
  if (app == null) {
    launchDenialSettings(ref, page: page);
    return;
  }
  final shell = ref.read(referenceShellProvider.notifier);
  final launcher = ref.read(appLauncherProvider);
  final running = launcher.findOpenWindow(
    app,
    ref.read(referenceShellProvider).openAppWindows,
  );
  if (running != null) {
    final flight = shell.activateAppFromLauncher(
      window: running,
      appName: app.name,
      iconPath: app.iconPath,
      sourceRect: from,
    );
    if (flight == null) shell.focusWindow(running);
    launchDenialSettings(ref, page: page);
    return;
  }
  final requestId = shell.beginAppLaunch(
    appName: app.name,
    iconPath: app.iconPath,
    expectedAppIds: launcher.expectedWindowAppIds(app),
    sourceRect: from,
  );
  final started = launchDenialSettings(
    ref,
    page: page,
    launchRequestId: requestId,
  );
  if (!started && requestId != null) shell.failAppLaunch(requestId);
}

/// Catalog ids understood by Settings. SIM controls live on Mobile network.
enum ConnectionSettingsPage {
  wifi,
  bluetooth,
  mobile;

  void open(WidgetRef ref) => openDenialSettingsPage(ref, name);
}

/// Mobile network › Data usage, divergence's count and limits. Its id in
/// Settings' catalog.
const dataUsageSettingsPage = 'data-usage';

/// Mobile network › Apps and mobile data: what each app used and may use.
const dataAppsSettingsPage = 'data-apps';

/// Opens Settings on [page] from the shade: the shade closes and a running
/// Settings window comes forward. Nothing opens under the lock screen.
void openDenialSettingsPage(WidgetRef ref, String page) {
  final state = ref.read(referenceShellProvider);
  if (state.lockLayerVisible) return;
  final shell = ref.read(referenceShellProvider.notifier);
  shell.closeQuickSettings();
  for (final window in state.allOpenAppWindows) {
    if (isDenialSettingsApplicationId(window.appId)) {
      shell.focusWindow(window);
      break;
    }
  }
  launchDenialSettings(ref, page: page);
}

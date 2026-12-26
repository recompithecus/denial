/// Opening Settings at a page from a plugin.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'environment.dart';
import 'state.dart' show denialBridgeProvider;

/// Opens a Settings page by its id in Settings' catalog.
typedef SettingsPageOpener = void Function(WidgetRef ref, String page);

/// How this shell opens Settings at a page. A shell with surfaces over its
/// windows, or a lock screen, overrides it: to put the surfaces away first,
/// and to open nothing while it is locked. Without that Settings starts at the
/// page, whatever is over the windows.
final settingsPageOpenerProvider = Provider<SettingsPageOpener>(
  (ref) =>
      (ref, page) => launchDenialSettings(ref, page: page),
);

/// Opens Settings at the plugin page whose `ShellSettingsPage.id` is [id],
/// for a tile or a card that has more to say there. The reference desktop
/// closes quick settings first and brings a running Settings forward, which
/// then turns to the page; while its lock screen shows it opens nothing.
/// Another shell does what its [settingsPageOpenerProvider] says.
void openPluginSettingsPage(WidgetRef ref, String id) =>
    ref.read(settingsPageOpenerProvider)(ref, pluginSettingsPage(id));

/// The Settings page id of the plugin page whose `ShellSettingsPage.id` is
/// [id]: Settings opens that plugin's own page for it.
String pluginSettingsPage(String id) => 'plugin:$id';

/// Starts Settings, at [page] when there is one. A running Settings receives
/// the page from the new process; focusing its window alone would leave the
/// page before open. A new window ends the launch transition
/// [launchRequestId] names.
bool launchDenialSettings(WidgetRef ref, {String? page, int? launchRequestId}) {
  final binary = ref
      .read(startupEnvironmentProvider)['DENIAL_SETTINGS_BINARY']
      ?.trim();
  return ref.read(denialBridgeProvider).launchApplication(<String>[
    binary == null || binary.isEmpty ? 'denial-settings' : binary,
    if (page != null) '--page=$page',
  ], launchRequestId: launchRequestId);
}

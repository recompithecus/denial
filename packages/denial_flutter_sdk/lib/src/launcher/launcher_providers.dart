import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/startup_environment.dart';
import 'runtime_paths.dart';
import 'services/app_store_pages.dart';
import 'services/app_uninstaller.dart';
import 'services/desktop_app_details_reader.dart';
import 'services/desktop_app_visibility.dart';
import 'services/screen_power_service.dart';

final runtimePathsProvider = Provider<RuntimePaths>((ref) {
  return RuntimePaths(
    environment: ref.watch(startupEnvironmentProvider).values,
  );
});

final homeTitleProvider = Provider<String>((ref) => 'denia-home');

final screenPowerServiceProvider = Provider<ScreenPowerService>((ref) {
  return ScreenPowerService(paths: ref.watch(runtimePathsProvider));
});

final desktopAppVisibilityProvider = Provider<DesktopAppVisibility>((ref) {
  return DesktopAppVisibility(paths: ref.watch(runtimePathsProvider));
});

final desktopAppDetailsReaderProvider = Provider<DesktopAppDetailsReader>((
  ref,
) {
  return DesktopAppDetailsReader(paths: ref.watch(runtimePathsProvider));
});

final appUninstallerProvider = Provider<AppUninstaller>((ref) {
  return AppUninstaller(paths: ref.watch(runtimePathsProvider));
});

final appStorePagesProvider = Provider<AppStorePages>((ref) {
  return const AppStorePages();
});

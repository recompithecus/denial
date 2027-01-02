import 'dart:async';
import 'dart:io';

import '../models/desktop_app_details.dart';
import '../runtime_paths.dart';
import 'appimage_removal.dart';
import 'droidloom_control.dart';

/// Removes an app through the program that installed it. Its desktop entry
/// goes with it, and the launcher's watcher takes it off home.
class AppUninstaller {
  const AppUninstaller({
    required this.paths,
    this.droidloom = const DroidloomControl(),
  });

  /// Whose trash and data directory an AppImage's removal uses.
  final RuntimePaths paths;
  final DroidloomControl droidloom;

  /// Android may have to start before it can remove an app.
  static const Duration _droidloomAnswer = Duration(seconds: 150);
  static const Duration _flatpakAnswer = Duration(minutes: 5);

  /// Removes the app; returns why it could not, or null when it is gone.
  Future<String?> uninstall(DesktopAppInstaller installer) {
    return switch (installer) {
      FlatpakInstaller() => _flatpak(installer),
      DroidloomInstaller() => _droidloom(installer),
      AppImageInstaller() => AppImageRemoval(paths: paths).remove(installer),
    };
  }

  Future<String?> _flatpak(FlatpakInstaller installer) async {
    try {
      final result = await Process.run('flatpak', [
        'uninstall',
        '--noninteractive',
        '-y',
        installer.systemWide ? '--system' : '--user',
        installer.appId,
      ]).timeout(_flatpakAnswer);
      if (result.exitCode == 0) return null;
      final said = '${result.stderr}'.trim();
      return said.isEmpty ? 'flatpak exited with ${result.exitCode}' : said;
    } on ProcessException catch (error) {
      return error.message;
    } on TimeoutException {
      return 'flatpak did not finish';
    }
  }

  Future<String?> _droidloom(DroidloomInstaller installer) async {
    final answer = await droidloom.request({
      'command': 'application_action',
      'package': installer.package,
      'user': installer.androidUser,
      'action': 'uninstall',
    }, timeout: _droidloomAnswer);
    return switch (answer) {
      DroidloomDone() => null,
      DroidloomFailed(:final reason) => reason,
    };
  }
}

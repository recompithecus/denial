import 'dart:io';

import 'package:denial_sdk/applications.dart' show DesktopApp;
import 'package:path/path.dart' as p;

import '../models/desktop_app_details.dart';
import '../runtime_paths.dart';

/// Reads what an app's menu needs from its desktop entry and the catalog
/// does not hold: who installed the app.
class DesktopAppDetailsReader {
  const DesktopAppDetailsReader({required this._paths});

  final RuntimePaths _paths;

  Future<DesktopAppDetails> load(DesktopApp app) async {
    final List<String> lines;
    try {
      lines = await File(app.desktopPath).readAsLines();
    } on FileSystemException {
      return DesktopAppDetails.none;
    } on FormatException {
      return DesktopAppDetails.none;
    }
    return DesktopAppDetails(
      installer: installerOf(
        desktopEntryGroup(lines),
        app.desktopPath,
        userHome: _paths.homeDir,
      ),
    );
  }

  /// The keys of the `[Desktop Entry]` group; a repeated group adds to the
  /// first.
  static Map<String, String> desktopEntryGroup(Iterable<String> lines) {
    final entry = <String, String>{};
    var inEntry = false;
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        inEntry = line == '[Desktop Entry]';
        continue;
      }
      final equals = line.indexOf('=');
      if (!inEntry || equals <= 0) continue;
      entry.putIfAbsent(
        line.substring(0, equals).trim(),
        () => line.substring(equals + 1).trim(),
      );
    }
    return entry;
  }

  /// Flatpak marks the entries it exports with `X-Flatpak`, Droidloom with
  /// `X-Droidloom-Package`. Nothing else says which installer may remove an
  /// app, so every other app has none.
  static DesktopAppInstaller? installerOf(
    Map<String, String> entry,
    String desktopPath, {
    required String userHome,
  }) {
    final package = entry['X-Droidloom-Package']?.trim();
    if (package != null && package.isNotEmpty) {
      return DroidloomInstaller(
        package,
        androidUser: int.tryParse(entry['X-Droidloom-User'] ?? '') ?? 0,
      );
    }
    final flatpak = entry['X-Flatpak']?.trim();
    if (flatpak != null && flatpak.isNotEmpty) {
      final userInstallation = p.join(userHome, '.local', 'share', 'flatpak');
      return FlatpakInstaller(
        flatpak,
        systemWide: !p.isWithin(userInstallation, desktopPath),
      );
    }
    return null;
  }
}

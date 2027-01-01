import 'dart:io';

import 'package:denial_sdk/applications.dart' show DesktopApp;
import 'package:path/path.dart' as p;

import '../models/desktop_app_details.dart';
import '../runtime_paths.dart';
import 'appimage_file.dart';
import 'desktop_exec_parser.dart';

/// Reads what an app's menu needs from its desktop entry and the catalog
/// does not hold: who installed the app, Flatpak, Droidloom or an AppImage
/// in the user's home.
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
    final entry = desktopEntryGroup(lines);
    return DesktopAppDetails(
      installer:
          installerOf(entry, app.desktopPath, userHome: _paths.homeDir) ??
          await appImageInstallerOf(
            argv: const DesktopExecParser().parse(app.exec, app),
            desktopPath: app.desktopPath,
            icon: entry['Icon']?.trim(),
            homepage: homepageOf(entry),
            paths: _paths,
          ),
    );
  }

  /// No key for an app's website is standard; these are the ones AppImage
  /// tools write. `URL` belongs to link entries, which some tools reuse.
  static String? homepageOf(Map<String, String> entry) {
    for (final key in const ['X-AppImage-Homepage', 'X-AppImage-URL', 'URL']) {
      final value = entry[key]?.trim();
      final uri = value == null ? null : Uri.tryParse(value);
      if (uri != null && (uri.isScheme('https') || uri.isScheme('http'))) {
        return value;
      }
    }
    return null;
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
  /// `X-Droidloom-Package`. An AppImage is known by the file its command
  /// runs ([appImageInstallerOf]); every other app has no installer.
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

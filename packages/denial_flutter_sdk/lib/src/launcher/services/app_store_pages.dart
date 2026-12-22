import 'dart:async';
import 'dart:io';

import '../models/desktop_app_details.dart';
import 'droidloom_control.dart';

/// Finds where an app's page opens, from the program that installed it:
///
/// * Flatpak: a software centre's `appstream://` page when one handles
///   that scheme, else Flathub's page for an app from the `flathub` remote.
/// * Android: the store that installed the package, when Droidloom names
///   it and it is a store; while Droidloom does not name installers, the
///   host's handler for `market://` (the stores Droidloom exports declare
///   it). Never for Android's own system apps.
/// * AppImage: the website its entry names, else the GitHub releases its
///   update information points at.
///
/// Every other app, and every failed lookup, has no page.
class AppStorePages {
  const AppStorePages({
    this.droidloom = const DroidloomControl(),
    this.xdgMime = 'xdg-mime',
    this.flatpak = 'flatpak',
  });

  final DroidloomControl droidloom;

  /// The programs asked; tests name their own.
  final String xdgMime;
  final String flatpak;

  /// The menu waits for this, so a slow answer counts as none.
  static const Duration _answer = Duration(seconds: 2);

  /// Android stores that open `market://details` links, by package. An
  /// app installed by anything else (the package installer, adb) has no
  /// store to go back to.
  static const Set<String> androidStores = {
    'com.android.vending',
    'com.aurora.store',
    'org.fdroid.fdroid',
    'org.fdroid.basic',
    'com.looker.droidify',
    'com.machiav3lli.fdroid',
  };

  Future<AppStorePage?> find(DesktopAppInstaller? installer) async {
    return switch (installer) {
      null => null,
      FlatpakInstaller() => _flatpak(installer),
      DroidloomInstaller() => _android(installer),
      AppImageInstaller() => appImageWebsite(installer),
    };
  }

  Future<AppStorePage?> _flatpak(FlatpakInstaller installer) async {
    if (await _handles('appstream')) {
      return StoreLink('appstream://${installer.appId}');
    }
    final origin = await _output(flatpak, [
      'info',
      '--show-origin',
      installer.systemWide ? '--system' : '--user',
      installer.appId,
    ]);
    return origin == 'flathub'
        ? StoreLink('https://flathub.org/apps/${installer.appId}')
        : null;
  }

  Future<AppStorePage?> _android(DroidloomInstaller installer) async {
    final answer = await droidloom.request({
      'command': 'application_details',
      'package': installer.package,
      'user': installer.androidUser,
    }, timeout: _answer);
    if (answer is! DroidloomDone) return null;
    final application = answer.fields['application'];
    if (application is! Map || application['system'] != false) return null;
    final uri = 'market://details?id=${installer.package}';
    if (application.containsKey('installer')) {
      final store = application['installer'];
      return store is String && androidStores.contains(store)
          ? AndroidStoreLink(
              uri,
              store: store,
              androidUser: installer.androidUser,
            )
          : null;
    }
    return await _handles('market') ? StoreLink(uri) : null;
  }

  /// Whether an app is the default for links of [scheme].
  Future<bool> _handles(String scheme) async =>
      (await _output(xdgMime, [
        'query',
        'default',
        'x-scheme-handler/$scheme',
      ]))?.isNotEmpty ??
      false;

  /// What [program] prints when it succeeds.
  Future<String?> _output(String program, List<String> arguments) async {
    try {
      final result = await Process.run(program, arguments).timeout(_answer);
      return result.exitCode == 0 ? '${result.stdout}'.trim() : null;
    } on ProcessException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
}

/// An AppImage's website: the one its entry names, else the releases page
/// of the GitHub repository its update information (`gh-releases-zsync`)
/// names. Reading the AppStream data inside the image would need its
/// squashfs read and decompressed, too much for a menu.
AppStorePage? appImageWebsite(AppImageInstaller installer) {
  final homepage = installer.homepage;
  if (homepage != null) return WebsiteLink(homepage);
  final fields = installer.updateInformation?.split('|');
  if (fields == null || fields.length < 3 || fields[0] != 'gh-releases-zsync') {
    return null;
  }
  final name = RegExp(r'^[A-Za-z0-9_.-]+$');
  final owner = fields[1], repository = fields[2];
  if (!name.hasMatch(owner) || !name.hasMatch(repository)) return null;
  return WebsiteLink('https://github.com/$owner/$repository/releases');
}

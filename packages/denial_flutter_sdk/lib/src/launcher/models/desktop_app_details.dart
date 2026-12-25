import 'package:flutter/foundation.dart';

/// The program that installed an app, when it can also remove it.
@immutable
sealed class DesktopAppInstaller {
  const DesktopAppInstaller();
}

/// A Flatpak app, by its application ID.
final class FlatpakInstaller extends DesktopAppInstaller {
  const FlatpakInstaller(this.appId, {required this.systemWide});

  final String appId;

  /// Installed for every user (`--system`), not only this one (`--user`).
  final bool systemWide;
}

/// An Android app Droidloom exported to the launcher, by its package.
final class DroidloomInstaller extends DesktopAppInstaller {
  const DroidloomInstaller(this.package, {this.androidUser = 0});

  final String package;
  final int androidUser;
}

/// An AppImage in the user's home that its desktop entry runs, directly or
/// through `appimage-run`. Removing it moves the AppImage to the trash and
/// deletes the entry and the icons it put in the user's data directory.
final class AppImageInstaller extends DesktopAppInstaller {
  const AppImageInstaller(
    this.path, {
    required this.desktopPath,
    this.icon,
    this.homepage,
    this.updateInformation,
  });

  /// The AppImage file.
  final String path;

  /// Its desktop entry, in the user's applications directory.
  final String desktopPath;

  /// The entry's `Icon` value: a name or a path.
  final String? icon;

  /// The website its entry names, if any.
  final String? homepage;

  /// What the AppImage embeds to say where its updates come from, as
  /// `gh-releases-zsync|owner|repo|latest|file.zsync`.
  final String? updateInformation;
}

/// Where an app's page opens: in the store it came from, or on its own
/// website.
@immutable
sealed class AppStorePage {
  const AppStorePage(this.uri);

  final String uri;

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is AppStorePage &&
      other.uri == uri;

  @override
  int get hashCode => Object.hash(runtimeType, uri);
}

/// A store page that the host's handler for its scheme opens:
/// `appstream://`, `market://` or a Flathub address.
final class StoreLink extends AppStorePage {
  const StoreLink(super.uri);
}

/// An Android app's page in the Android store that installed it.
final class AndroidStoreLink extends AppStorePage {
  const AndroidStoreLink(
    super.uri, {
    required this.store,
    this.androidUser = 0,
  });

  /// The store's package.
  final String store;
  final int androidUser;
}

/// An app's own website, such as an AppImage's releases page.
final class WebsiteLink extends AppStorePage {
  const WebsiteLink(super.uri);
}

/// What an app's desktop entry says beyond the catalog: who installed it.
/// Read when an app's menu opens, not for every app. The app's shortcuts
/// are in the catalog ([DesktopApp.actions]).
@immutable
class DesktopAppDetails {
  const DesktopAppDetails({this.installer, this.storePage});

  static const DesktopAppDetails none = DesktopAppDetails();

  final DesktopAppInstaller? installer;

  /// Where its page opens; null when there is none to open.
  final AppStorePage? storePage;

  DesktopAppDetails withStorePage(AppStorePage? page) =>
      DesktopAppDetails(installer: installer, storePage: page);
}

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

/// What an app's desktop entry says beyond the catalog: who installed it.
/// Read when an app's menu opens, not for every app. The app's shortcuts
/// are in the catalog ([DesktopApp.actions]).
@immutable
class DesktopAppDetails {
  const DesktopAppDetails({this.installer});

  static const DesktopAppDetails none = DesktopAppDetails();

  final DesktopAppInstaller? installer;
}

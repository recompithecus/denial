import 'package:flutter/foundation.dart';

/// One of an app's own shortcuts: a `[Desktop Action <id>]` group of its
/// desktop entry, such as Firefox's "New Private Window".
@immutable
class DesktopAppAction {
  const DesktopAppAction({
    required this.id,
    required this.name,
    required this.exec,
    this.iconPath,
  });

  final String id;
  final String name;

  /// Desktop-entry data with field codes, as [DesktopApp.exec].
  final String exec;

  /// The action's own icon, when it names one that resolves.
  final String? iconPath;
}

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

/// What an app's desktop entry says beyond the catalog: its shortcuts and
/// who installed it. Read when an app's menu opens, not for every app.
@immutable
class DesktopAppDetails {
  const DesktopAppDetails({
    this.actions = const <DesktopAppAction>[],
    this.installer,
  });

  static const DesktopAppDetails none = DesktopAppDetails();

  final List<DesktopAppAction> actions;
  final DesktopAppInstaller? installer;
}

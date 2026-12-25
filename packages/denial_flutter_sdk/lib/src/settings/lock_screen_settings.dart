// The lock screen's settings. shell_settings.dart exports them and reads
// them from the document's lockScreen object (_lockScreenFromJson).
import 'package:flutter/foundation.dart';

/// What the always-on display shows beside the fingerprint mark
/// (`lockScreen.alwaysOnContent`).
enum AlwaysOnContent {
  /// The lock screen's picture, darkened, with its subject, the time and the
  /// date.
  wallpaper,

  /// The time and the date on black.
  clock,

  /// The picture the app [ShellLockScreenSettings.alwaysOnApp] draws, with
  /// the time and the date on black. Without one, as [clock].
  app,
}

/// Where the lock screen's own picture sits
/// (`lockScreen.wallpaperPlacement`): covering the screen, the point [x], [y]
/// kept in place (-1 to 1, as `Alignment`), enlarged by [zoom] about it.
@immutable
class LockWallpaperPlacement {
  const LockWallpaperPlacement({this.x = 0, this.y = 0, this.zoom = 1});

  static const double maximumZoom = 4;

  final double x;
  final double y;
  final double zoom;

  LockWallpaperPlacement copyWith({double? x, double? y, double? zoom}) =>
      LockWallpaperPlacement(
        x: x ?? this.x,
        y: y ?? this.y,
        zoom: zoom ?? this.zoom,
      );

  Map<String, Object> toJson() => <String, Object>{
    'x': x,
    'y': y,
    'zoom': zoom,
  };

  factory LockWallpaperPlacement.fromJson(Object? value) {
    final json = value is Map ? value : const <String, Object?>{};
    double read(String key, double fallback, double minimum, double maximum) {
      final number = json[key];
      return number is num && number.isFinite
          ? number.toDouble().clamp(minimum, maximum)
          : fallback;
    }

    return LockWallpaperPlacement(
      x: read('x', 0, -1, 1),
      y: read('y', 0, -1, 1),
      zoom: read('zoom', 1, 1, maximumZoom),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LockWallpaperPlacement &&
      other.x == x &&
      other.y == y &&
      other.zoom == zoom;

  @override
  int get hashCode => Object.hash(x, y, zoom);
}

/// Which side of a tablet's landscape lock screen keeps the PIN pad.
enum LockPadSide { left, right }

/// Visual layout for the lock screen clock.
enum LockClockStyle { classic, editorial, stacked, compact, mono }

/// What a button at the bottom of the phone's lock screen starts:
/// `none`, `flashlight`, `camera` or `app:<desktop entry id>`.
@immutable
class LockShortcut {
  const LockShortcut._(this.value);

  const LockShortcut.app(String desktopEntry)
    : value = '$_appPrefix$desktopEntry';

  static const none = LockShortcut._('none');
  static const flashlight = LockShortcut._('flashlight');
  static const camera = LockShortcut._('camera');
  static const _appPrefix = 'app:';

  /// As the settings keep it.
  final String value;

  /// Null for a value no shortcut has.
  static LockShortcut? parse(Object? value) => switch (value) {
    'none' => none,
    'flashlight' => flashlight,
    'camera' => camera,
    final String app
        when app.startsWith(_appPrefix) && app.length > _appPrefix.length =>
      LockShortcut._(app),
    _ => null,
  };

  /// The desktop entry of the app it opens, for `app:<id>` alone.
  String? get app =>
      value.startsWith(_appPrefix) ? value.substring(_appPrefix.length) : null;

  @override
  bool operator ==(Object other) =>
      other is LockShortcut && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

@immutable
class ShellLockScreenSettings {
  const ShellLockScreenSettings({
    this.useSystemWallpaper = true,
    this.wallpaper = '',
    this.wallpaperPlacement = const LockWallpaperPlacement(),
    this.alwaysOnContent,
    this.alwaysOnApp = '',
    this.dimAmount = 0.24,
    this.blurRadius = 8,
    this.clockStyle = LockClockStyle.classic,
    this.clockScale = 1,
    this.showSystemStatus = true,
    this.showClockBattery = true,
    this.fingerprintUnlock = true,
    this.callsApp = defaultCallsApp,
    this.clockApp = defaultClockApp,
    this.shortcutLeft = LockShortcut.flashlight,
    this.shortcutRight = LockShortcut.camera,
    this.cameraApp = defaultCameraApp,
    this.tabletPadSide = LockPadSide.right,
    this.tabletClockX = 0.5,
    this.tabletClockY = defaultTabletClockY,
    this.tabletClockScale = defaultTabletClockScale,
    this.keyringAfterRestart = true,
  });

  static const defaultCallsApp = 'org.denialwm.Calls';
  static const defaultClockApp = 'org.denialwm.Clock';
  static const defaultCameraApp = 'org.denialwm.Camera';

  /// Where a tablet's clock sits by default: a little above a third of the
  /// screen, as on a phone.
  static const double defaultTabletClockY = 0.27;
  static const double defaultTabletClockScale = 1.25;
  static const double minimumTabletClockScale = 0.6;
  static const double maximumTabletClockScale = 1.8;

  final bool useSystemWallpaper;

  /// Persisted wallpaper resource. Empty follows the desktop wallpaper.
  final String wallpaper;

  /// Where [wallpaper] sits. A followed wallpaper keeps its own place.
  final LockWallpaperPlacement wallpaperPlacement;

  /// What the always-on display shows; deniald reads it too. Null, the key
  /// is missing: an app's picture when one offers it, the clock alone over a
  /// moving wallpaper, else the wallpaper.
  final AlwaysOnContent? alwaysOnContent;

  /// The desktop entry, without `.desktop`, of the app that draws the
  /// always-on display with [AlwaysOnContent.app]. deniald hands the shell
  /// that app's picture and no other's.
  final String alwaysOnApp;
  final double dimAmount;
  final double blurRadius;
  final LockClockStyle clockStyle;
  final double clockScale;
  final bool showSystemStatus;

  /// The battery line with the clock; off with [showSystemStatus] too.
  final bool showClockBattery;

  /// The lock screen offers the fingerprint reader; Denial reads this
  /// itself and keeps the reader unarmed when it is off.
  final bool fingerprintUnlock;

  /// The desktop entry of the calls app. While its call notification stands,
  /// this app's window shows over the lock screen and takes touch there.
  final String callsApp;

  /// The desktop entry of the clock app. While its `alarm.ringing` notification
  /// stands, this app's window shows over the lock screen and takes touch there.
  final String clockApp;

  /// What the lock screen's bottom left and bottom right buttons start.
  final LockShortcut shortcutLeft;
  final LockShortcut shortcutRight;

  /// The desktop entry of the app [LockShortcut.camera] opens. Denial shows
  /// it over the lock screen when the entry says `X-Denial-LockScreen=camera`;
  /// any other app opens once the phone is unlocked.
  final String cameraApp;

  /// A tablet in landscape keeps a third of its lock screen for the PIN pad,
  /// on this side; the clock and notifications use the other two thirds.
  final LockPadSide tabletPadSide;

  /// The centre of a tablet's clock, as fractions of the width beside the
  /// pad and of the screen's height. The lock screen keeps the clock inside.
  final double tabletClockX;
  final double tabletClockY;

  /// The size of a tablet's clock; phones use [clockScale].
  final double tabletClockScale;

  /// At the first unlock with the PIN after a restart, Denial asks for the
  /// keyring password too, so apps find their saved keys unlocked. Off,
  /// the keyring asks when an app first needs a key.
  final bool keyringAfterRestart;

  ShellLockScreenSettings copyWith({
    bool? useSystemWallpaper,
    String? wallpaper,
    LockWallpaperPlacement? wallpaperPlacement,
    AlwaysOnContent? alwaysOnContent,
    String? alwaysOnApp,
    double? dimAmount,
    double? blurRadius,
    LockClockStyle? clockStyle,
    double? clockScale,
    bool? showSystemStatus,
    bool? showClockBattery,
    bool? fingerprintUnlock,
    String? callsApp,
    String? clockApp,
    LockShortcut? shortcutLeft,
    LockShortcut? shortcutRight,
    String? cameraApp,
    LockPadSide? tabletPadSide,
    double? tabletClockX,
    double? tabletClockY,
    double? tabletClockScale,
    bool? keyringAfterRestart,
  }) {
    return ShellLockScreenSettings(
      useSystemWallpaper: useSystemWallpaper ?? this.useSystemWallpaper,
      wallpaper: wallpaper ?? this.wallpaper,
      wallpaperPlacement: wallpaperPlacement ?? this.wallpaperPlacement,
      alwaysOnContent: alwaysOnContent ?? this.alwaysOnContent,
      alwaysOnApp: alwaysOnApp ?? this.alwaysOnApp,
      dimAmount: dimAmount ?? this.dimAmount,
      blurRadius: blurRadius ?? this.blurRadius,
      clockStyle: clockStyle ?? this.clockStyle,
      clockScale: clockScale ?? this.clockScale,
      showSystemStatus: showSystemStatus ?? this.showSystemStatus,
      showClockBattery: showClockBattery ?? this.showClockBattery,
      fingerprintUnlock: fingerprintUnlock ?? this.fingerprintUnlock,
      callsApp: callsApp ?? this.callsApp,
      clockApp: clockApp ?? this.clockApp,
      shortcutLeft: shortcutLeft ?? this.shortcutLeft,
      shortcutRight: shortcutRight ?? this.shortcutRight,
      cameraApp: cameraApp ?? this.cameraApp,
      tabletPadSide: tabletPadSide ?? this.tabletPadSide,
      tabletClockX: tabletClockX ?? this.tabletClockX,
      tabletClockY: tabletClockY ?? this.tabletClockY,
      tabletClockScale: tabletClockScale ?? this.tabletClockScale,
      keyringAfterRestart: keyringAfterRestart ?? this.keyringAfterRestart,
    );
  }

  Map<String, Object> toJson() {
    return <String, Object>{
      'useSystemWallpaper': useSystemWallpaper,
      'wallpaper': wallpaper,
      'wallpaperPlacement': wallpaperPlacement.toJson(),
      'alwaysOnContent': ?alwaysOnContent?.name,
      'alwaysOnApp': alwaysOnApp,
      'dimAmount': dimAmount,
      'blurRadius': blurRadius,
      'clockStyle': clockStyle.name,
      'clockScale': clockScale,
      'showSystemStatus': showSystemStatus,
      'showClockBattery': showClockBattery,
      'fingerprintUnlock': fingerprintUnlock,
      'callsApp': callsApp,
      'clockApp': clockApp,
      'shortcutLeft': shortcutLeft.value,
      'shortcutRight': shortcutRight.value,
      'cameraApp': cameraApp,
      'tabletPadSide': tabletPadSide.name,
      'tabletClockX': tabletClockX,
      'tabletClockY': tabletClockY,
      'tabletClockScale': tabletClockScale,
      'keyringAfterRestart': keyringAfterRestart,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is ShellLockScreenSettings &&
        other.useSystemWallpaper == useSystemWallpaper &&
        other.wallpaper == wallpaper &&
        other.wallpaperPlacement == wallpaperPlacement &&
        other.alwaysOnContent == alwaysOnContent &&
        other.alwaysOnApp == alwaysOnApp &&
        other.dimAmount == dimAmount &&
        other.blurRadius == blurRadius &&
        other.clockStyle == clockStyle &&
        other.clockScale == clockScale &&
        other.showSystemStatus == showSystemStatus &&
        other.showClockBattery == showClockBattery &&
        other.fingerprintUnlock == fingerprintUnlock &&
        other.callsApp == callsApp &&
        other.clockApp == clockApp &&
        other.shortcutLeft == shortcutLeft &&
        other.shortcutRight == shortcutRight &&
        other.cameraApp == cameraApp &&
        other.tabletPadSide == tabletPadSide &&
        other.tabletClockX == tabletClockX &&
        other.tabletClockY == tabletClockY &&
        other.tabletClockScale == tabletClockScale &&
        other.keyringAfterRestart == keyringAfterRestart;
  }

  @override
  int get hashCode => Object.hash(
    useSystemWallpaper,
    wallpaper,
    wallpaperPlacement,
    alwaysOnContent,
    alwaysOnApp,
    dimAmount,
    blurRadius,
    clockStyle,
    clockScale,
    Object.hash(showSystemStatus, showClockBattery, keyringAfterRestart),
    fingerprintUnlock,
    callsApp,
    clockApp,
    shortcutLeft,
    shortcutRight,
    cameraApp,
    tabletPadSide,
    tabletClockX,
    tabletClockY,
    tabletClockScale,
  );
}

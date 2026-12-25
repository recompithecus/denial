// The lock screen's settings. shell_settings.dart exports them and reads
// them from the document's lockScreen object (_lockScreenFromJson).
import 'package:flutter/foundation.dart';

/// Which side of a tablet's landscape lock screen keeps the PIN pad.
enum LockPadSide { left, right }

/// Visual layout for the lock screen clock.
enum LockClockStyle { classic, editorial, stacked, compact, mono }

@immutable
class ShellLockScreenSettings {
  const ShellLockScreenSettings({
    this.useSystemWallpaper = true,
    this.wallpaper = '',
    this.dimAmount = 0.24,
    this.blurRadius = 8,
    this.clockStyle = LockClockStyle.classic,
    this.clockScale = 1,
    this.showSystemStatus = true,
    this.fingerprintUnlock = true,
    this.callsApp = defaultCallsApp,
    this.clockApp = defaultClockApp,
    this.tabletPadSide = LockPadSide.right,
    this.tabletClockX = 0.5,
    this.tabletClockY = defaultTabletClockY,
    this.tabletClockScale = defaultTabletClockScale,
    this.keyringAfterRestart = true,
  });

  static const defaultCallsApp = 'org.denialwm.Calls';
  static const defaultClockApp = 'org.denialwm.Clock';

  /// Where a tablet's clock sits by default: a little above a third of the
  /// screen, as on a phone.
  static const double defaultTabletClockY = 0.27;
  static const double defaultTabletClockScale = 1.25;
  static const double minimumTabletClockScale = 0.6;
  static const double maximumTabletClockScale = 1.8;

  final bool useSystemWallpaper;

  /// Persisted wallpaper resource. Empty follows the desktop wallpaper.
  final String wallpaper;
  final double dimAmount;
  final double blurRadius;
  final LockClockStyle clockStyle;
  final double clockScale;
  final bool showSystemStatus;

  /// The lock screen offers the fingerprint reader; Denial reads this
  /// itself and keeps the reader unarmed when it is off.
  final bool fingerprintUnlock;

  /// The desktop entry of the calls app. While its call notification stands,
  /// this app's window shows over the lock screen and takes touch there.
  final String callsApp;

  /// The desktop entry of the clock app. While its `alarm.ringing` notification
  /// stands, this app's window shows over the lock screen and takes touch there.
  final String clockApp;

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
    double? dimAmount,
    double? blurRadius,
    LockClockStyle? clockStyle,
    double? clockScale,
    bool? showSystemStatus,
    bool? fingerprintUnlock,
    String? callsApp,
    String? clockApp,
    LockPadSide? tabletPadSide,
    double? tabletClockX,
    double? tabletClockY,
    double? tabletClockScale,
    bool? keyringAfterRestart,
  }) {
    return ShellLockScreenSettings(
      useSystemWallpaper: useSystemWallpaper ?? this.useSystemWallpaper,
      wallpaper: wallpaper ?? this.wallpaper,
      dimAmount: dimAmount ?? this.dimAmount,
      blurRadius: blurRadius ?? this.blurRadius,
      clockStyle: clockStyle ?? this.clockStyle,
      clockScale: clockScale ?? this.clockScale,
      showSystemStatus: showSystemStatus ?? this.showSystemStatus,
      fingerprintUnlock: fingerprintUnlock ?? this.fingerprintUnlock,
      callsApp: callsApp ?? this.callsApp,
      clockApp: clockApp ?? this.clockApp,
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
      'dimAmount': dimAmount,
      'blurRadius': blurRadius,
      'clockStyle': clockStyle.name,
      'clockScale': clockScale,
      'showSystemStatus': showSystemStatus,
      'fingerprintUnlock': fingerprintUnlock,
      'callsApp': callsApp,
      'clockApp': clockApp,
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
        other.dimAmount == dimAmount &&
        other.blurRadius == blurRadius &&
        other.clockStyle == clockStyle &&
        other.clockScale == clockScale &&
        other.showSystemStatus == showSystemStatus &&
        other.fingerprintUnlock == fingerprintUnlock &&
        other.callsApp == callsApp &&
        other.clockApp == clockApp &&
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
    dimAmount,
    blurRadius,
    clockStyle,
    clockScale,
    showSystemStatus,
    fingerprintUnlock,
    callsApp,
    clockApp,
    tabletPadSide,
    tabletClockX,
    tabletClockY,
    tabletClockScale,
    keyringAfterRestart,
  );
}

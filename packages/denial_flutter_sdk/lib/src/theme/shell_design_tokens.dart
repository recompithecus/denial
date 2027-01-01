import 'package:flutter/foundation.dart';

import '../icons/shell_engine_fonts.dart' show isEngineFont;
import 'shell_accent_rule.dart';
import 'shell_closing_tokens.dart';
import 'shell_color_tokens.dart';
import 'shell_component_tokens.dart';
import 'shell_elevation_tokens.dart';
import 'shell_home_tokens.dart';
import 'shell_lock_tokens.dart';
import 'shell_motion_scale.dart';
import 'shell_notification_tokens.dart';
import 'shell_radius_scale.dart';
import 'shell_recents_tokens.dart';
import 'shell_shade_tokens.dart';
import 'shell_space_scale.dart';
import 'shell_state_style.dart';
import 'shell_top_bar_tokens.dart';
import 'shell_type_scale.dart';

/// A theme's design tokens: everything about the shell's look that is not a
/// user setting. [ShellThemeData] carries one set; the user's settings
/// (colours, accent, roundness, opacity, font) apply on top.
///
/// Values are compared by identity: a theme returns the same instance
/// every time, so a rebuild with the same theme notifies nobody.
@immutable
class ShellDesignTokens {
  const ShellDesignTokens({
    required this.id,
    this.fontFamily = '',
    this.colors = ShellColorTokens.denial,
    this.type = ShellTypeScale.denial,
    this.space = ShellSpaceScale.denial,
    this.radii = ShellRadiusScale.denial,
    this.surfaces,
    this.states = ShellStateStyle.denial,
    this.elevation = ShellElevationTokens.denial,
    this.motion = ShellMotionScale.denial,
    this.shade = ShellShadeTokens.denial,
    this.accent = ShellAccentRule.denial,
    this.closing = ShellClosingTokens.denial,
    this.home = ShellHomeTokens.denial,
    this.lock = ShellLockTokens.denial,
    this.notifications = ShellNotificationTokens.denial,
    this.recents = ShellRecentsTokens.denial,
    this.topBar = ShellTopBarTokens.denial,
    this.components = ShellComponentTokens.denial,
    this.withoutPackageFonts,
  });

  /// The id of Denial's own look: the theme used when the setting names
  /// none, or one this build does not have.
  static const String denialId = 'denial';

  /// Denial's own look, unchanged.
  static const ShellDesignTokens denial = ShellDesignTokens(id: denialId);

  /// The theme's id, as `appearance.theme` names it.
  final String id;

  /// The UI face when the user chose none; empty keeps the system's.
  final String fontFamily;

  /// The surfaces, inks and lines, light and dark.
  final ShellColorTokens colors;
  final ShellTypeScale type;
  final ShellSpaceScale space;
  final ShellRadiusScale radii;

  /// Opaque or glass; null leaves it to the user's transparency setting.
  final ShellSurfaces? surfaces;
  final ShellStateStyle states;

  /// The outline and shadow of what floats.
  final ShellElevationTokens elevation;
  final ShellMotionScale motion;
  final ShellShadeTokens shade;

  /// How the user's chosen colour becomes the accent.
  final ShellAccentRule accent;

  /// How notifications clear and dialogs close: crosses or words.
  final ShellClosingTokens closing;

  /// Home on a phone: names under icons, the drawer, folders, the hold
  /// menu and the home editor.
  final ShellHomeTokens home;

  /// The phone's lock screen: the PIN stage, keypad and hints.
  final ShellLockTokens lock;

  /// A phone's notification cards.
  final ShellNotificationTokens notifications;

  /// Recents on a phone: the cards' names and fit, and the load under them.
  final ShellRecentsTokens recents;

  /// The desktop's system bar.
  final ShellTopBarTokens topBar;

  /// The shapes of whole parts, each one of the shell's kinds.
  final ShellComponentTokens components;

  /// This theme as a file without fonts beside it gives it, where its package
  /// brings some: each family it names is the system's to find. Null when it
  /// brings none. Read it through [ShellThemeData.trusted].
  final ShellDesignTokens? withoutPackageFonts;

  /// This theme with its surfaces made of [surfaces].
  ShellDesignTokens withSurfaces(ShellSurfaces surfaces) => _with(
    surfaces: surfaces,
    withoutPackageFonts: withoutPackageFonts?.withSurfaces(surfaces),
  );

  /// This theme, naming no font of the engine's as its own.
  ShellDesignTokens withoutEngineFont() => isEngineFont(fontFamily)
      ? _with(
          fontFamily: '',
          surfaces: surfaces,
          withoutPackageFonts: withoutPackageFonts,
        )
      : this;

  /// This theme with [plain] as its [withoutPackageFonts].
  ShellDesignTokens besides(ShellDesignTokens plain) =>
      _with(surfaces: surfaces, withoutPackageFonts: plain);

  /// This theme with the sizes of a checked copy.
  ShellDesignTokens sized({
    required ShellTypeScale type,
    required ShellSpaceScale space,
    required ShellStateStyle states,
    required ShellShadeTokens shade,
    required ShellHomeTokens home,
    required ShellLockTokens lock,
  }) => _with(
    surfaces: surfaces,
    withoutPackageFonts: withoutPackageFonts,
    type: type,
    space: space,
    states: states,
    shade: shade,
    home: home,
    lock: lock,
  );

  ShellDesignTokens _with({
    String? fontFamily,
    ShellTypeScale? type,
    ShellSpaceScale? space,
    ShellStateStyle? states,
    ShellShadeTokens? shade,
    ShellHomeTokens? home,
    ShellLockTokens? lock,
    required ShellSurfaces? surfaces,
    required ShellDesignTokens? withoutPackageFonts,
  }) => ShellDesignTokens(
    id: id,
    fontFamily: fontFamily ?? this.fontFamily,
    colors: colors,
    type: type ?? this.type,
    space: space ?? this.space,
    radii: radii,
    surfaces: surfaces,
    states: states ?? this.states,
    elevation: elevation,
    motion: motion,
    shade: shade ?? this.shade,
    accent: accent,
    closing: closing,
    home: home ?? this.home,
    lock: lock ?? this.lock,
    notifications: notifications,
    recents: recents,
    topBar: topBar,
    components: components,
    withoutPackageFonts: withoutPackageFonts,
  );
}

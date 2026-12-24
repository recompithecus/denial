part of 'shell_theme_codec.dart';

ShellColorTokens _colorTokens(ShellThemeFields f, ShellColorTokens d) {
  f.check(
    f.gives('light') == f.gives('dark'),
    'light and dark come together: the user picks which one shows',
  );
  return ShellColorTokens(
    light: f.object('light', d.light, _colorScheme),
    dark: f.object('dark', d.dark, _colorScheme),
  );
}

ShellColorScheme _colorScheme(ShellThemeFields f, ShellColorScheme d) {
  final colors = ShellColorScheme(
    brightness: d.brightness,
    background: f.field('background', d.background, As.color),
    surfaceContainerLow: f.field(
      'surfaceContainerLow',
      d.surfaceContainerLow,
      As.color,
    ),
    surfaceContainer: f.field('surfaceContainer', d.surfaceContainer, As.color),
    surfaceContainerHigh: f.field(
      'surfaceContainerHigh',
      d.surfaceContainerHigh,
      As.color,
    ),
    surfaceContainerHighest: f.field(
      'surfaceContainerHighest',
      d.surfaceContainerHighest,
      As.color,
    ),
    textPrimary: f.field('textPrimary', d.textPrimary, As.color),
    panelText: f.field('panelText', d.panelText, As.color),
    textSecondary: f.field('textSecondary', d.textSecondary, As.color),
    textTertiary: f.field('textTertiary', d.textTertiary, As.color),
    panelBackground: f.field('panelBackground', d.panelBackground, As.color),
    panelBackgroundBottom: f.field(
      'panelBackgroundBottom',
      d.panelBackgroundBottom,
      As.color,
    ),
    panelHighlight: f.field('panelHighlight', d.panelHighlight, As.color),
    tileOff: f.field('tileOff', d.tileOff, As.color),
    tileIcon: f.field('tileIcon', d.tileIcon, As.color),
    chip: f.field('chip', d.chip, As.color),
    overviewScrim: f.field('overviewScrim', d.overviewScrim, As.color),
    hairline: f.field('hairline', d.hairline, As.color),
    hairlineSoft: f.field('hairlineSoft', d.hairlineSoft, As.color),
    hairlineWindow: f.field('hairlineWindow', d.hairlineWindow, As.color),
    windowFrameSurface: f.field(
      'windowFrameSurface',
      d.windowFrameSurface,
      As.color,
    ),
    shadow: f.field('shadow', d.shadow, As.color),
    shadowSoft: f.field('shadowSoft', d.shadowSoft, As.color),
    sliderThumb: f.field('sliderThumb', d.sliderThumb, As.color),
    brightnessTrack: f.field('brightnessTrack', d.brightnessTrack, As.color),
    volumeTrack: f.field('volumeTrack', d.volumeTrack, As.color),
    wallpaperEffectTrack: f.field(
      'wallpaperEffectTrack',
      d.wallpaperEffectTrack,
      As.color,
    ),
    gestureArmed: f.field('gestureArmed', d.gestureArmed, As.color),
    gesturePill: f.field('gesturePill', d.gesturePill, As.color),
    launchSurface: f.field('launchSurface', d.launchSurface, As.color),
    fallbackAppIcon: f.field('fallbackAppIcon', d.fallbackAppIcon, As.color),
    performanceGood: f.field('performanceGood', d.performanceGood, As.color),
    performanceWarning: f.field(
      'performanceWarning',
      d.performanceWarning,
      As.color,
    ),
    performanceBad: f.field('performanceBad', d.performanceBad, As.color),
    glyphInactive: f.field('glyphInactive', d.glyphInactive, As.color),
  );
  final fault = shellTextFault(colors);
  f.check(fault == null, fault ?? '');
  return colors;
}

/// The least contrast of the text you act on and read, and of the text
/// beside it.
const double shellPrimaryContrast = 4.5;
const double shellSecondaryContrast = 3;

/// The least alpha of a surface with text on it. Glass is not a colour's to
/// make: `surfaces` and the user's setting do, over these colours.
const double shellSurfaceAlpha = 0.9;

/// What makes [colors]' text unreadable on a surface it is drawn on, or
/// null. The surfaces count as opaque, and must come close to it: what shows
/// through one is the wallpaper's, which no theme knows.
///
/// [ShellColorScheme.windowFrameSurface] is not among them: it lies behind
/// a window's own picture and carries no text.
String? shellTextFault(ShellColorScheme colors) {
  final surfaces = {
    'background': colors.background,
    'surfaceContainerLow': colors.surfaceContainerLow,
    'surfaceContainer': colors.surfaceContainer,
    'surfaceContainerHigh': colors.surfaceContainerHigh,
    'surfaceContainerHighest': colors.surfaceContainerHighest,
    'panelBackground': colors.panelBackground,
    'panelBackgroundBottom': colors.panelBackgroundBottom,
    'tileOff': colors.tileOff,
    'tileIcon': colors.tileIcon,
    'chip': colors.chip,
    'launchSurface': colors.launchSurface,
  };
  final inks = [
    ('textPrimary', colors.textPrimary, shellPrimaryContrast),
    ('panelText', colors.panelText, shellPrimaryContrast),
    ('textSecondary', colors.textSecondary, shellSecondaryContrast),
    // What the lock, the prompts and the power menus say in: a wrong PIN, how
    // long to wait, why something is off, and what switches the phone off.
    ('textTertiary', colors.textTertiary, shellSecondaryContrast),
    ('performanceWarning', colors.performanceWarning, shellSecondaryContrast),
    ('performanceBad', colors.performanceBad, shellSecondaryContrast),
  ];
  for (final MapEntry(key: name, value: color) in surfaces.entries) {
    if (color.a < shellSurfaceAlpha) {
      return '$name has an alpha of ${color.a.toStringAsFixed(2)}, '
          'under $shellSurfaceAlpha: text on it needs a surface';
    }
    final surface = color.withValues(alpha: 1);
    for (final (ink, text, least) in inks) {
      final contrast = shellContrast(Color.alphaBlend(text, surface), surface);
      if (contrast < least) {
        return '$ink on $name has a contrast of '
            '${contrast.toStringAsFixed(2)}, under $least';
      }
    }
  }
  return null;
}

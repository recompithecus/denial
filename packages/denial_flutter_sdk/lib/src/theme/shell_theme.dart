import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'backdrop_blur_level.dart';
import '../icons/shell_engine_fonts.dart' show isEngineFont;
import 'shell_accent_rule.dart';
import 'shell_checked_tokens.dart';
import 'glass_configuration.dart';
import 'motion.dart';
import 'shell_color_scheme.dart';
import 'shell_density.dart';
import 'shell_design_tokens.dart';
import 'shell_space_scale.dart';
import 'shell_state_style.dart';
import 'shell_text_theme.dart';
import 'shell_type_scale.dart';
import 'tokens.dart';

part 'shell_accent_palette.dart';
part 'shell_theme_resolution.dart';
part 'window_glass_shading.dart';

@immutable
class ShellThemeData {
  const ShellThemeData({
    this.colors = ShellColorScheme.dark,
    Color accent = ShellBrandColors.defaultAccent,
    this.fontFamily = '',
    this.cornerRadiusScale = ShellRoundness.normal,
    this.windowCornerRadiusScale = ShellRoundness.normal,
    this.panelOpacity = ShellOpacity.panel,
    this.cardOpacity = ShellOpacity.card,
    this._transparencyMode = ShellTransparencyMode.blur,
    this.backdropBlurLevel = ShellBackdropBlurLevel.fast,
    this.backdropBlurOpacityThreshold = 0.2,
    this.glass = const ShellGlassConfiguration(),
    this.focusedWindowBorderEnabled = true,
    this.focusedWindowBorderWidth = 1,
    this.focusedWindowOpacity = 1,
    this.unfocusedWindowOpacity = 1,
    this.liquidAnimations = true,
    this.tokens = ShellDesignTokens.denial,
    this._resolvedTextTheme,
    this._resolvedAccentPalette,
    this._resolvedGeneratedColorScheme,
  }) : accentSeed = accent;

  final ShellColorScheme colors;
  final Color accentSeed;

  /// The user's UI face; empty takes the theme's, [effectiveFontFamily].
  final String fontFamily;

  /// The theme's design tokens: type, spacing, radii, states and motion.
  final ShellDesignTokens tokens;
  final ShellTextTheme? _resolvedTextTheme;
  final ShellAccentPalette? _resolvedAccentPalette;
  final ColorScheme? _resolvedGeneratedColorScheme;

  /// The roundness of everything the shell rounds inside its surfaces.
  final double cornerRadiusScale;

  /// The roundness of window corners and of the outermost corners of shell
  /// surfaces ([panelRadius], [outerRadius]).
  final double windowCornerRadiusScale;
  final double panelOpacity;
  final double cardOpacity;
  final ShellTransparencyMode _transparencyMode;
  final ShellBackdropBlurLevel backdropBlurLevel;
  final double backdropBlurOpacityThreshold;
  final ShellGlassConfiguration glass;
  final bool focusedWindowBorderEnabled;

  /// How wide the focused window's border is, in logical pixels, while
  /// [focusedWindowBorderEnabled] colours it. Other windows keep a hairline.
  final double focusedWindowBorderWidth;
  final double focusedWindowOpacity;
  final double unfocusedWindowOpacity;

  /// Whether the shell's liquid controls move: beads, pours, sloshing
  /// surfaces, squash and stretch (`docs/LIQUID_MOTION.md`). Off, they settle
  /// at once, as with reduced motion. Read it through [liquidMotionReducedOf].
  final bool liquidAnimations;

  static final Expando<_ShellThemeResolution> _resolutionCache =
      Expando<_ShellThemeResolution>('ShellThemeData resolution');

  static final _checkedCache = Expando<ShellThemeData>('checked theme');
  static final _trustedCache = Expando<ShellThemeData>('trusted theme');
  static final _isChecked = Expando<bool>('is a checked theme');

  /// Whether this is a [checked] copy, or needs none.
  bool get isChecked => _plain || (_isChecked[this] ?? false);

  /// This theme with nothing in it that hides a control: every ink at 3:1 on
  /// every surface as it is painted, and every size a control needs within a
  /// floor and a limit ([checkedTokens]). What someone unlocks, types or
  /// confirms with takes its colours and sizes from here and never from the
  /// theme itself. The same instance when there is nothing to change, as in
  /// Denial without a theme.
  ShellThemeData get checked {
    if (isChecked) return this;
    return _checkedCache[this] ??= _check();
  }

  ShellThemeData _check() {
    var look = copyWith(
      tokens: checkedTokens(tokens),
      // Midway between two themes the accent is not one of either's.
      accentPalette: _resolvedAccentPalette,
      generatedColorScheme: _resolvedGeneratedColorScheme,
    );
    bool lost(Color ink) =>
        shellInkOnAll(ink, look._resolution.grounds) == null;
    if (lost(colors.panelText)) {
      // The cards show so much of what is under them that no ink can be read
      // on all of it: whole ones, then.
      look = look.copyWith(
        cardOpacity: 1,
        glass: look.glass.copyWith(opacity: 1),
        accentPalette: _resolvedAccentPalette,
        generatedColorScheme: _resolvedGeneratedColorScheme,
      );
    }
    final grounds = look._resolution.grounds;
    Color read(Color ink) =>
        shellInkOnAll(ink, grounds) ?? shellFadedInk(ink, 1, grounds);
    // A panel that runs between two colours has a middle that neither is.
    final across = shellReadAcross(
      colors.panelBackground,
      colors.panelBackgroundBottom,
      [
        colors.textPrimary,
        colors.panelText,
        colors.textSecondary,
        colors.textTertiary,
        colors.performanceBad,
        look._resolution.accentInk,
      ].map(read),
    );
    final inks = colors.withInks(
      read,
      panelBottom: across ? null : colors.panelBackground,
    );
    if (inks != colors) {
      look = look.copyWith(
        colors: inks,
        accentPalette: _resolvedAccentPalette,
        generatedColorScheme: _resolvedGeneratedColorScheme,
      );
    }
    _isChecked[look] = true;
    return look;
  }

  /// This theme for a [ShellTrustedControls]: [checked], and no font of a
  /// package's file in it.
  ShellThemeData get trusted {
    final plain = tokens.withoutPackageFonts ?? tokens.withoutEngineFont();
    if (identical(plain, tokens) && !isEngineFont(fontFamily)) return checked;
    return _trustedCache[this] ??= copyWith(
      tokens: plain,
      fontFamily: isEngineFont(fontFamily) ? '' : fontFamily,
      accentPalette: _resolvedAccentPalette,
      generatedColorScheme: _resolvedGeneratedColorScheme,
    ).checked;
  }

  _ShellThemeResolution get _resolution =>
      _resolutionCache[this] ??= _ShellThemeResolution(this);

  /// What surfaces are made of: the theme's, when it says, else the user's.
  ShellTransparencyMode get transparencyMode =>
      tokens.surfaces?.transparencyMode ?? _transparencyMode;

  double get backdropBlurSigma => backdropBlurLevel.sigma;

  double get backdropBlurDownsampleScale => backdropBlurLevel.downsampleScale;

  bool get backdropBlurEnabled => transparencyMode != ShellTransparencyMode.off;

  /// Resolves the selected backdrop material while retaining immutable filter
  /// configurations across surfaces with identical geometry.
  ImageFilterConfig backdropFilterConfigAt(
    double strength, {
    BorderRadius borderRadius = BorderRadius.zero,
    bool useWindowAlphaThreshold = false,
    bool singleWindowSurface = false,
  }) => _resolution.backdropFilterConfigAt(
    strength,
    borderRadius: borderRadius,
    useWindowAlphaThreshold: useWindowAlphaThreshold,
    singleWindowSurface: singleWindowSurface,
  );

  /// The frost alone of the window material: the blur that
  /// [backdropFilterConfigAt] applies before any glass shading. A backdrop
  /// frosted once with it can be shared by translucent windows, each shading
  /// its part with [windowGlassShading].
  ImageFilterConfig get windowFrostConfig => _resolution.windowFrostConfig;

  /// The full-strength window glass without its frost, for a backdrop
  /// already frosted with [windowFrostConfig]. Null unless the mode is glass:
  /// the blur material is its frost alone.
  WindowGlassShading? get windowGlassShading => _resolution.windowGlassShading;

  Brightness get brightness => colors.brightness;

  /// Semantic text roles resolved once for this immutable theme value.
  ShellTextTheme get text => _resolution.text;

  /// Seed-derived accent roles resolved once for this immutable theme value.
  ShellAccentPalette get accentPalette => _resolution.accentPalette;

  /// Denial without a theme, whose colours are all its own.
  bool get _plain => identical(tokens, ShellDesignTokens.denial);

  /// The accent where it is written or drawn with, not filled with
  /// ([shellInkOnAll]).
  Color get accentInk => _plain ? accent : _resolution.accentInk;

  /// The ink of what is off or cannot be used now.
  Color get inactiveInk =>
      _plain ? colors.glyphInactive : _resolution.inactiveInk;

  /// [own] where it can be read over [fills], the lowest first, else the
  /// stronger of white and black ([shellInkOn]). For whatever stands on a
  /// fill that a theme sets apart from the surfaces its inks are checked on.
  Color inkOn(Color own, List<Color> fills, {double least = 3}) =>
      _plain ? own : shellInkOn(own, fills, least: least);

  /// [ink] at [share] of its strength where it can be read so on each of
  /// [grounds], else whole ([shellFadedInk]).
  Color fadedInk(
    Color ink,
    double share,
    List<Color> grounds, {
    double least = 3,
  }) => _plain
      ? ink.withValues(alpha: ink.a * share)
      : shellFadedInk(ink, share, grounds, least: least);

  /// [surface] as it is painted on a panel, which shows through it where it is
  /// not opaque.
  Color painted(Color surface) => surface.a == 1
      ? surface
      : Color.alphaBlend(surface, colors.panelBackground.withValues(alpha: 1));

  /// How the one chosen, or what is on, is drawn over [ground]
  /// ([shellMarkOn]).
  ShellMark markOn(
    Color own, {
    required Color ground,
    required Color ink,
    Color? off,
    Color? rest,
  }) => _plain
      ? (fill: own, ink: ink)
      : shellMarkOn(own, ground: ground, ink: ink, off: off, rest: rest);

  /// Whether this is Denial without a theme.
  bool get isPlain => _plain;

  /// How strong a button that cannot be used is drawn: [share], or as much
  /// more as leaves [ink] on [fill] in sight over [ground].
  double fadedButton(
    double share, {
    required Color ink,
    required Color fill,
    required Color ground,
  }) {
    if (_plain) return share;
    final under = ground.withValues(alpha: 1);
    final whole = Color.alphaBlend(fill, under);
    final label = Color.alphaBlend(ink, whole);
    for (var shown = share; shown < 1; shown += 0.05) {
      if (shellContrast(
            Color.lerp(under, label, shown)!,
            Color.lerp(under, whole, shown)!,
          ) >=
          1.8) {
        return shown;
      }
    }
    return 1;
  }

  /// [tint] no stronger than [inks] can be read over ([shellTintUnder]).
  Color tintUnder(Color tint, List<Color> inks, Color surface) =>
      _plain ? tint : shellTintUnder(tint, inks, surface);

  /// The fill behind selected text: [own] while [ink] can be read on it over
  /// [field], else a light veil of the ink. A field draws its text in one
  /// ink, selected or not.
  Color selectionOn(Color own, {required Color ink, required Color field}) {
    if (_plain) return own;
    final ground = field.withValues(alpha: 1);
    final fill = Color.alphaBlend(own, ground);
    return shellDrawnContrast(ink, fill) >= 3
        ? own
        : shellTintUnder(ink.withValues(alpha: 0.25), [ink], ground);
  }

  /// The normalized primary role. [accentSeed] is the persisted source color.
  Color get accent => accentPalette.primary;

  /// Scales a component's base radius by the interface roundness.
  double scaledRadius(double radius) => radius * cornerRadiusScale;

  Radius radius(double baseRadius) => _resolution.radius(baseRadius);

  BorderRadius borderRadius(double baseRadius) =>
      _resolution.borderRadius(baseRadius);

  /// Scales a base radius by the window roundness, for the outermost corners
  /// of a shell surface: a panel's own edge, a menu's, a bar card's. What
  /// sits inside it takes [scaledRadius] and [borderRadius].
  double outerRadius(double radius) => radius * windowCornerRadiusScale;

  /// [outerRadius] as a [BorderRadius].
  BorderRadius outerBorderRadius(double baseRadius) =>
      _resolution.outerBorderRadius(baseRadius);

  double get windowRadius => outerRadius(tokens.radii.panel);

  double get notificationRadius => scaledRadius(tokens.radii.notification);

  double get tileRadius => scaledRadius(tokens.radii.tile);

  double get tileWideRadius => scaledRadius(tokens.radii.tileWide);

  /// The outermost corners of a shell panel (dashboard, launcher, flyout,
  /// HUD, dialog): the window roundness, so panels and windows share one
  /// shape. Cards, buttons and fields inside the panel keep the interface
  /// roundness.
  double get panelRadius => outerRadius(tokens.radii.panel);

  /// A panel-sized surface inside a panel, such as a detail sheet that opens
  /// in the Dashboard: the interface roundness, like the rest of a panel's
  /// insides.
  double get nestedPanelRadius => scaledRadius(tokens.radii.panel);

  double get chipRadius => scaledRadius(tokens.radii.chip);

  double get roundButtonRadius => scaledRadius(tokens.radii.roundButton);

  /// The theme's base radius for [density] at the interface roundness: a
  /// floating panel's or a group's corners.
  double baseRadius(ShellDensity density) =>
      scaledRadius(tokens.radii.baseFor(density));

  /// The UI face: the user's, or the theme's when the user chose none.
  String get effectiveFontFamily =>
      fontFamily.isEmpty ? tokens.fontFamily : fontFamily;

  /// [effectiveFontFamily] for text that a painter draws, which inherits
  /// none; null for the system's.
  String? get paintedFontFamily =>
      effectiveFontFamily.isEmpty ? null : effectiveFontFamily;

  /// The theme's type steps for [density].
  ShellTypeSteps type(ShellDensity density) => tokens.type.of(density);

  /// The theme's spacing for [density].
  ShellSpace space(ShellDensity density) => tokens.space.of(density);

  /// How far a highlight stands in from its row for [density].
  double highlightInset(ShellDensity density) =>
      tokens.states.highlightInset?.of(density) ??
      tokens.space.of(density).unit * tokens.states.highlightShare;

  /// The fill of a surface [tier]: opaque when the theme separates tiers by
  /// tone, otherwise with the card or panel opacity, as Denial's own.
  Color surface(ShellSurfaceTier tier) => _resolution.surface(tier);

  /// The normalized backing opacity shared by panels, notifications, and HUDs.
  /// With transparency off, a theme with opaque tiers draws panels and
  /// cards opaque: without a blur, what shows through is only noise.
  double get effectivePanelOpacity =>
      transparencyMode == ShellTransparencyMode.glass
      ? glass.opacity.clamp(0.0, 1.0).toDouble()
      : _opaqueWithoutBlur
      ? 1.0
      : panelOpacity.clamp(ShellOpacity.minimumPanel, 1.0).toDouble();

  double get effectiveCardOpacity =>
      transparencyMode == ShellTransparencyMode.glass
      ? effectivePanelOpacity
      : _opaqueWithoutBlur
      ? 1.0
      : cardOpacity.clamp(ShellOpacity.minimumCard, 1.0).toDouble();

  bool get _opaqueWithoutBlur =>
      (tokens.states.opaqueTiers || tokens.surfaces == ShellSurfaces.opaque) &&
      transparencyMode == ShellTransparencyMode.off;

  Color panelColor(Color color) => _resolution.panelColor(color);

  LinearGradient panelGradient(Color top, Color bottom) =>
      _resolution.panelGradient(top, bottom);

  Color cardColor(Color color) => _resolution.cardColor(color);

  /// Scope application content to window glass without changing the shell's
  /// panel setting or fading semantic foregrounds through widget opacity.
  /// Legacy shell-material consumers only. Applications using
  /// DenialApplicationTheme must preserve both opacities instead of remapping.
  ShellThemeData forWindowSurfaces() =>
      copyWith(glass: glass.copyWith(opacity: glass.windowOpacity));

  LinearGradient cardGradient(Color top, Color bottom) =>
      _resolution.cardGradient(top, bottom);

  /// Material compatibility theme resolved once for this immutable value.
  ThemeData toMaterialTheme() => _resolution.materialTheme;

  ShellThemeData copyWith({
    ShellColorScheme? colors,
    Color? accent,
    String? fontFamily,
    double? cornerRadiusScale,
    double? windowCornerRadiusScale,
    double? panelOpacity,
    double? cardOpacity,
    ShellTransparencyMode? transparencyMode,
    ShellBackdropBlurLevel? backdropBlurLevel,
    double? backdropBlurOpacityThreshold,
    ShellGlassConfiguration? glass,
    bool? focusedWindowBorderEnabled,
    double? focusedWindowBorderWidth,
    double? focusedWindowOpacity,
    double? unfocusedWindowOpacity,
    bool? liquidAnimations,
    ShellDesignTokens? tokens,
    ShellAccentPalette? accentPalette,
    ColorScheme? generatedColorScheme,
  }) {
    return ShellThemeData(
      resolvedAccentPalette: accentPalette,
      resolvedGeneratedColorScheme: generatedColorScheme,
      tokens: tokens ?? this.tokens,
      colors: colors ?? this.colors,
      accent: accent ?? accentSeed,
      fontFamily: fontFamily ?? this.fontFamily,
      cornerRadiusScale: cornerRadiusScale ?? this.cornerRadiusScale,
      windowCornerRadiusScale:
          windowCornerRadiusScale ?? this.windowCornerRadiusScale,
      panelOpacity: panelOpacity ?? this.panelOpacity,
      cardOpacity: cardOpacity ?? this.cardOpacity,
      transparencyMode: transparencyMode ?? _transparencyMode,
      backdropBlurLevel: backdropBlurLevel ?? this.backdropBlurLevel,
      backdropBlurOpacityThreshold:
          backdropBlurOpacityThreshold ?? this.backdropBlurOpacityThreshold,
      glass: glass ?? this.glass,
      focusedWindowBorderEnabled:
          focusedWindowBorderEnabled ?? this.focusedWindowBorderEnabled,
      focusedWindowBorderWidth:
          focusedWindowBorderWidth ?? this.focusedWindowBorderWidth,
      focusedWindowOpacity: focusedWindowOpacity ?? this.focusedWindowOpacity,
      unfocusedWindowOpacity:
          unfocusedWindowOpacity ?? this.unfocusedWindowOpacity,
      liquidAnimations: liquidAnimations ?? this.liquidAnimations,
    );
  }

  static ShellThemeData lerp(
    ShellThemeData first,
    ShellThemeData second,
    double t,
  ) {
    if (t <= 0) {
      return first;
    }
    if (t >= 1) {
      return second;
    }
    final colorsMatch = first.colors == second.colors;
    final accentsMatch = first.accentSeed == second.accentSeed;
    final tokensMatch = identical(first.tokens, second.tokens);
    final fontsMatch =
        first.fontFamily == second.fontFamily &&
        first.effectiveFontFamily == second.effectiveFontFamily;
    final colorInputsMatch = colorsMatch && accentsMatch && tokensMatch;
    double blend(double a, double b) => a + (b - a) * t;
    return ShellThemeData(
      tokens: t < 0.5 ? first.tokens : second.tokens,
      colors: colorsMatch
          ? first.colors
          : ShellColorScheme.lerp(first.colors, second.colors, t),
      accent: accentsMatch
          ? first.accentSeed
          : Color.lerp(first.accentSeed, second.accentSeed, t)!,
      fontFamily: t < 0.5 ? first.fontFamily : second.fontFamily,
      resolvedTextTheme: colorsMatch && fontsMatch && tokensMatch
          ? first.text
          : ShellTextTheme.lerp(first.text, second.text, t),
      resolvedAccentPalette: colorInputsMatch
          ? first.accentPalette
          : ShellAccentPalette.lerp(
              first.accentPalette,
              second.accentPalette,
              t,
            ),
      resolvedGeneratedColorScheme: colorInputsMatch
          ? first._resolution.generatedColorScheme
          : ColorScheme.lerp(
              first._resolution.generatedColorScheme,
              second._resolution.generatedColorScheme,
              t,
            ),
      cornerRadiusScale: blend(
        first.cornerRadiusScale,
        second.cornerRadiusScale,
      ),
      windowCornerRadiusScale: blend(
        first.windowCornerRadiusScale,
        second.windowCornerRadiusScale,
      ),
      panelOpacity: blend(first.panelOpacity, second.panelOpacity),
      cardOpacity: blend(first.cardOpacity, second.cardOpacity),
      transparencyMode: t < 0.5
          ? first._transparencyMode
          : second._transparencyMode,
      backdropBlurLevel: t < 0.5
          ? first.backdropBlurLevel
          : second.backdropBlurLevel,
      backdropBlurOpacityThreshold: blend(
        first.backdropBlurOpacityThreshold,
        second.backdropBlurOpacityThreshold,
      ),
      glass: ShellGlassConfiguration.lerp(first.glass, second.glass, t),
      focusedWindowBorderEnabled: t < 0.5
          ? first.focusedWindowBorderEnabled
          : second.focusedWindowBorderEnabled,
      focusedWindowBorderWidth: blend(
        first.focusedWindowBorderWidth,
        second.focusedWindowBorderWidth,
      ),
      focusedWindowOpacity: blend(
        first.focusedWindowOpacity,
        second.focusedWindowOpacity,
      ),
      unfocusedWindowOpacity: blend(
        first.unfocusedWindowOpacity,
        second.unfocusedWindowOpacity,
      ),
      liquidAnimations: t < 0.5
          ? first.liquidAnimations
          : second.liquidAnimations,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellThemeData &&
        other.colors == colors &&
        other.accentSeed == accentSeed &&
        other.fontFamily == fontFamily &&
        other.cornerRadiusScale == cornerRadiusScale &&
        other.windowCornerRadiusScale == windowCornerRadiusScale &&
        other.panelOpacity == panelOpacity &&
        other.cardOpacity == cardOpacity &&
        other._transparencyMode == _transparencyMode &&
        other.backdropBlurLevel == backdropBlurLevel &&
        other.backdropBlurOpacityThreshold == backdropBlurOpacityThreshold &&
        other.glass == glass &&
        other.focusedWindowBorderEnabled == focusedWindowBorderEnabled &&
        other.focusedWindowBorderWidth == focusedWindowBorderWidth &&
        other.focusedWindowOpacity == focusedWindowOpacity &&
        other.unfocusedWindowOpacity == unfocusedWindowOpacity &&
        other.liquidAnimations == liquidAnimations &&
        identical(other.tokens, tokens);
  }

  @override
  int get hashCode => Object.hash(
    colors,
    accentSeed,
    fontFamily,
    cornerRadiusScale,
    windowCornerRadiusScale,
    panelOpacity,
    cardOpacity,
    _transparencyMode,
    backdropBlurLevel,
    backdropBlurOpacityThreshold,
    glass,
    focusedWindowBorderEnabled,
    focusedWindowBorderWidth,
    focusedWindowOpacity,
    unfocusedWindowOpacity,
    liquidAnimations,
    identityHashCode(tokens),
  );
}

class ShellTheme extends InheritedWidget {
  const ShellTheme({required this.data, required super.child, super.key});

  final ShellThemeData data;

  static ShellThemeData of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ShellTheme>()?.data ??
        const ShellThemeData();
  }

  static ShellColorScheme colorsOf(BuildContext context) => of(context).colors;

  @override
  bool updateShouldNotify(covariant ShellTheme oldWidget) {
    return oldWidget.data != data;
  }
}

/// Whether liquid motion settles at once instead of moving: the user turned
/// liquid animations off in Appearance, or the system asks for reduced
/// motion. Every liquid control asks this, never [MediaQuery] alone.
bool liquidMotionReducedOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    !ShellTheme.of(context).liquidAnimations ||
    !ShellTheme.of(context).tokens.motion.liquid;

class AnimatedShellTheme extends ImplicitlyAnimatedWidget {
  const AnimatedShellTheme({
    required this.data,
    required this.child,
    required super.duration,
    super.curve = Curves.easeInOut,
    super.key,
  });

  final ShellThemeData data;
  final Widget child;

  @override
  AnimatedWidgetBaseState<AnimatedShellTheme> createState() =>
      _AnimatedShellThemeState();
}

/// Installs the interpolated semantic base style below [AnimatedShellTheme].
class ShellDefaultTextStyle extends StatelessWidget {
  const ShellDefaultTextStyle({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle(style: context.shellTheme.text.base, child: child);
  }
}

class _AnimatedShellThemeState
    extends AnimatedWidgetBaseState<AnimatedShellTheme> {
  _ShellThemeDataTween? _theme;

  @override
  void initState() {
    super.initState();
    Motion.useCurves(widget.data.tokens.motion.curves);
  }

  @override
  void didUpdateWidget(covariant AnimatedShellTheme oldWidget) {
    super.didUpdateWidget(oldWidget);
    Motion.useCurves(widget.data.tokens.motion.curves);
  }

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _theme = visitor(
      _theme,
      widget.data,
      (dynamic value) => _ShellThemeDataTween(begin: value as ShellThemeData),
    ) as _ShellThemeDataTween?;
  }

  @override
  Widget build(BuildContext context) {
    return ShellTheme(data: _theme!.evaluate(animation), child: widget.child);
  }
}

class _ShellThemeDataTween extends Tween<ShellThemeData> {
  _ShellThemeDataTween({super.begin});

  @override
  ShellThemeData lerp(double t) => ShellThemeData.lerp(begin!, end!, t);
}

extension ShellThemeBuildContext on BuildContext {
  ShellThemeData get shellTheme => ShellTheme.of(this);

  ShellColorScheme get shellColors => ShellTheme.colorsOf(this);

  /// The theme's checked copy ([ShellThemeData.checked]), for a control that
  /// is not below a [ShellTrustedControls].
  ShellThemeData get checkedTheme => ShellTheme.of(this).checked;

  /// The theme's design tokens.
  ShellDesignTokens get shellTokens => ShellTheme.of(this).tokens;
}

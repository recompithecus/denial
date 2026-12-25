part of 'shell_theme.dart';

/// Lazily memoizes derived objects by [ShellThemeData] identity.
///
/// Keeping the cache outside the immutable value preserves const construction.
/// Interpolated animation values also benefit: every widget in one transition
/// frame shares the same derived text and accent objects, while an accent-only
/// shell frame never pays to construct a complete Material [ThemeData].
class _ShellThemeResolution {
  _ShellThemeResolution(this.theme);

  final ShellThemeData theme;
  final Map<double, Radius> _radii = <double, Radius>{};
  final Map<double, BorderRadius> _borderRadii = <double, BorderRadius>{};
  final Map<double, BorderRadius> _outerBorderRadii = <double, BorderRadius>{};
  final Map<Color, Color> _panelColors = <Color, Color>{};
  final Map<Color, Color> _cardColors = <Color, Color>{};
  final Map<({Color top, Color bottom}), LinearGradient> _panelGradients =
      <({Color top, Color bottom}), LinearGradient>{};
  final Map<({Color top, Color bottom}), LinearGradient> _cardGradients =
      <({Color top, Color bottom}), LinearGradient>{};

  Radius radius(double baseRadius) => _radii.putIfAbsent(
    baseRadius,
    () => Radius.circular(theme.scaledRadius(baseRadius)),
  );

  BorderRadius borderRadius(double baseRadius) => _borderRadii.putIfAbsent(
    baseRadius,
    () => BorderRadius.circular(theme.scaledRadius(baseRadius)),
  );

  BorderRadius outerBorderRadius(double baseRadius) =>
      _outerBorderRadii.putIfAbsent(
        baseRadius,
        () => BorderRadius.circular(theme.outerRadius(baseRadius)),
      );

  Color get _glassBacking => theme.glass.appearance == ShellGlassAppearance.dark
      ? ShellMediaColors.darkness
      : ShellMediaColors.contrastLight;

  Color panelColor(Color color) => _panelColors.putIfAbsent(
    color,
    () =>
        (theme.transparencyMode == ShellTransparencyMode.glass
                ? _glassBacking
                : color)
            .withValues(alpha: theme.effectivePanelOpacity),
  );

  LinearGradient panelGradient(Color top, Color bottom) =>
      _panelGradients.putIfAbsent(
        (top: top, bottom: bottom),
        () => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[panelColor(top), panelColor(bottom)],
        ),
      );

  Color cardColor(Color color) => _cardColors.putIfAbsent(
    color,
    () =>
        (theme.transparencyMode == ShellTransparencyMode.glass
                ? _glassBacking
                : color)
            .withValues(alpha: theme.effectiveCardOpacity),
  );

  LinearGradient cardGradient(Color top, Color bottom) =>
      _cardGradients.putIfAbsent(
        (top: top, bottom: bottom),
        () => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[cardColor(top), cardColor(bottom)],
        ),
      );

  late final ShellTextTheme text =
      theme._resolvedTextTheme ??
      ShellTextTheme.from(
        theme.colors,
        fontFamily: theme.effectiveFontFamily,
        roles: theme.tokens.type.roles,
      );

  Color surface(ShellSurfaceTier tier) {
    final colors = theme.colors;
    final color = switch (tier) {
      ShellSurfaceTier.ground => colors.panelBackground,
      ShellSurfaceTier.tier1 => colors.surfaceContainer,
      ShellSurfaceTier.tier2 => colors.surfaceContainerHighest,
    };
    if (theme.tokens.states.opaqueTiers ||
        theme.tokens.surfaces == ShellSurfaces.opaque) {
      return color.withValues(alpha: 1);
    }
    return tier == ShellSurfaceTier.ground
        ? panelColor(color)
        : cardColor(color);
  }

  /// What an ink of the theme's may lie on, as it is painted.
  late final List<Color> grounds = shellGrounds(theme.colors, card: cardColor);

  late final Color accentInk =
      shellInkOnAll(accentPalette.primary, grounds) ?? theme.colors.panelText;

  /// The ink of what is off or cannot be used now. Fainter than text may be,
  /// and never fainter than Denial's own.
  late final Color inactiveInk =
      grounds.every(
        (ground) =>
            shellDrawnContrast(theme.colors.glyphInactive, ground) >= 2.3,
      )
      ? theme.colors.glyphInactive
      : theme.colors.textTertiary;

  late final ColorScheme generatedColorScheme =
      theme._resolvedGeneratedColorScheme ??
      _accentColorScheme(theme.accentSeed, theme.colors, theme.tokens.accent);

  late final ShellAccentPalette accentPalette =
      theme._resolvedAccentPalette ??
      switch (ShellAccentPalette._fromGenerated(
        generatedColorScheme,
        theme.colors,
      )) {
        final palette when theme.tokens.states.accentFills => palette,
        final palette => palette._withoutFills(
          theme.colors,
          theme.tokens.states,
        ),
      };

  static const int _materialStrengthSteps = 32;
  final Map<
    ({
      int strength,
      BorderRadius borderRadius,
      bool windowThreshold,
      bool singleWindowSurface,
    }),
    ImageFilterConfig
  >
  _backdropFilters = {};

  ImageFilterConfig backdropFilterConfigAt(
    double strength, {
    required BorderRadius borderRadius,
    required bool useWindowAlphaThreshold,
    required bool singleWindowSurface,
  }) {
    final step = (strength.clamp(0.0, 1.0) * _materialStrengthSteps)
        .round()
        .clamp(1, _materialStrengthSteps)
        .toInt();
    final key = (
      strength: step,
      borderRadius: borderRadius,
      windowThreshold: useWindowAlphaThreshold,
      singleWindowSurface: singleWindowSurface,
    );
    return _backdropFilters.putIfAbsent(key, () {
      final materialStrength = step / _materialStrengthSteps;
      final threshold = useWindowAlphaThreshold
          ? theme.backdropBlurOpacityThreshold.clamp(0.0, 1.0).toDouble()
          : null;
      if (theme.transparencyMode == ShellTransparencyMode.glass) {
        return _glassConfig(
          materialStrength,
          sigma: theme.glass.blurSigma * materialStrength,
          borderRadius: borderRadius,
          threshold: threshold,
          singleWindowSurface: singleWindowSurface,
        );
      }
      return ImageFilterConfig.blur(
        sigmaX: theme.backdropBlurSigma * materialStrength,
        sigmaY: theme.backdropBlurSigma * materialStrength,
        tileMode: ui.TileMode.clamp,
        downsampleScale: theme.backdropBlurDownsampleScale,
        backdropAlphaThreshold: threshold,
        backdropAlphaThresholdIsSingleSurface: singleWindowSurface,
      );
    });
  }

  late final ImageFilterConfig windowFrostConfig =
      theme.transparencyMode == ShellTransparencyMode.glass
      ? ImageFilterConfig.blur(
          sigmaX: theme.glass.blurSigma,
          sigmaY: theme.glass.blurSigma,
          tileMode: ui.TileMode.clamp,
          downsampleScale: theme.glass.quality,
        )
      : ImageFilterConfig.blur(
          sigmaX: theme.backdropBlurSigma,
          sigmaY: theme.backdropBlurSigma,
          tileMode: ui.TileMode.clamp,
          downsampleScale: theme.backdropBlurDownsampleScale,
        );

  late final WindowGlassShading? windowGlassShading =
      theme.transparencyMode == ShellTransparencyMode.glass
      ? WindowGlassShading(
          thickness: theme.glass.thickness,
          refraction: theme.glass.refraction,
          dispersion: theme.glass.dispersion,
          saturation: theme.glass.saturation,
          tint: accentPalette.primary,
          tintStrength: theme.glass.tintStrength,
          brightness: theme.glass.brightness,
          lightAngle: theme.glass.lightAngle * math.pi / 180,
          lightIntensity: theme.glass.lightIntensity,
          edgeStrength: theme.glass.edgeStrength,
          bevelWidthScale: theme.glass.bevelWidthScale,
          refractionDepthScale: theme.glass.refractionDepthScale,
          rimWidth: theme.glass.rimWidth,
          rimFalloff: theme.glass.rimFalloff,
          oppositeLightStrength: theme.glass.oppositeLightStrength,
        )
      : null;

  ImageFilterConfig _glassConfig(
    double materialStrength, {
    required double sigma,
    required BorderRadius borderRadius,
    required double? threshold,
    required bool singleWindowSurface,
  }) {
    final glass = theme.glass;
    return ImageFilterConfig.glass(
      sigmaX: sigma,
      sigmaY: sigma,
      topLeft: borderRadius.topLeft,
      topRight: borderRadius.topRight,
      bottomRight: borderRadius.bottomRight,
      bottomLeft: borderRadius.bottomLeft,
      downsampleScale: glass.quality,
      thickness: glass.thickness,
      refraction: glass.refraction * materialStrength,
      dispersion: glass.dispersion,
      saturation: 1 + (glass.saturation - 1) * materialStrength,
      tint: accentPalette.primary,
      tintStrength: glass.tintStrength * materialStrength,
      brightness: glass.brightness * materialStrength,
      lightAngle: glass.lightAngle * math.pi / 180,
      lightIntensity: glass.lightIntensity * materialStrength,
      edgeStrength: glass.edgeStrength * materialStrength,
      bevelWidthScale: glass.bevelWidthScale,
      refractionDepthScale: glass.refractionDepthScale,
      rimWidth: glass.rimWidth,
      rimFalloff: glass.rimFalloff,
      oppositeLightStrength: glass.oppositeLightStrength,
      backdropAlphaThreshold: threshold,
      backdropAlphaThresholdIsSingleSurface: singleWindowSurface,
    );
  }

  late final ThemeData materialTheme = ThemeData(
    brightness: theme.brightness,
    useMaterial3: true,
    fontFamily: theme.effectiveFontFamily.isEmpty
        ? null
        : theme.effectiveFontFamily,
    scaffoldBackgroundColor: ShellMediaColors.transparentDark,
    colorScheme: generatedColorScheme.copyWith(
      surface: theme.colors.background,
      onSurface: theme.colors.textPrimary,
      onSurfaceVariant: theme.colors.textSecondary,
      outline: theme.colors.hairline,
      outlineVariant: theme.colors.hairlineSoft,
      surfaceContainerLow: theme.colors.surfaceContainerLow,
      surfaceContainer: theme.colors.surfaceContainer,
      surfaceContainerHigh: theme.colors.surfaceContainerHigh,
      surfaceContainerHighest: theme.colors.surfaceContainerHighest,
      shadow: theme.colors.shadow,
    ),
    cardTheme: CardThemeData(
      color: cardColor(theme.colors.surfaceContainerLow),
      shape: RoundedRectangleBorder(
        borderRadius: theme.borderRadius(ShellRadii.tile),
      ),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: theme.outerBorderRadius(ShellRadii.panel),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: theme.borderRadius(ShellRadii.chip),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      border: OutlineInputBorder(
        borderRadius: theme.borderRadius(ShellRadii.chip),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: theme.borderRadius(ShellRadii.chip),
          ),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: theme.borderRadius(ShellRadii.chip),
          ),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: theme.borderRadius(ShellRadii.chip),
          ),
        ),
      ),
    ),
  );
}

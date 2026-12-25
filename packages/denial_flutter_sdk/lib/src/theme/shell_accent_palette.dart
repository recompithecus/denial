part of 'shell_theme.dart';

@immutable
class ShellAccentPalette {
  const ShellAccentPalette._({
    required this.primary,
    required this.onPrimary,
    required this.container,
    required this.onContainer,
    required this.onContainerSecondary,
    required this.mutedContainer,
    required this.onMutedContainer,
    required this.subtle,
    required this.outline,
    required this.selection,
  });

  factory ShellAccentPalette.from(
    Color source, [
    ShellColorScheme colors = ShellColorScheme.dark,
  ]) {
    return ShellAccentPalette._fromGenerated(
      _accentColorScheme(source, colors),
      colors,
    );
  }

  /// The palette of a theme that keeps the accent for what is on: its filled
  /// roles are the upper tier and the inks on it.
  ShellAccentPalette _withoutFills(
    ShellColorScheme colors,
    ShellStateStyle states,
  ) => ShellAccentPalette._(
    primary: primary,
    onPrimary: onPrimary,
    container: colors.surfaceContainerHighest.withValues(alpha: 1),
    onContainer: colors.panelText,
    onContainerSecondary: colors.textSecondary,
    mutedContainer: colors.surfaceContainer.withValues(alpha: 1),
    onMutedContainer: colors.panelText,
    subtle: colors.panelText.withValues(alpha: states.hover),
    outline: colors.hairline,
    selection: colors.panelText.withValues(alpha: states.veil),
  );

  factory ShellAccentPalette._fromGenerated(
    ColorScheme generated,
    ShellColorScheme colors,
  ) {
    final primary = generated.primary;
    final container = generated.primaryContainer;
    final mutedContainer = _tintedSurface(
      primary,
      colors,
      colors.brightness == Brightness.dark ? 0.22 : 0.12,
    );
    final onContainer = _contrastForeground(container);
    return ShellAccentPalette._(
      primary: primary,
      onPrimary: generated.onPrimary,
      container: container,
      onContainer: onContainer,
      onContainerSecondary: onContainer.withValues(alpha: 0.78),
      mutedContainer: mutedContainer,
      onMutedContainer: _contrastForeground(mutedContainer),
      subtle: primary.withValues(alpha: 0.10),
      outline: primary.withValues(alpha: 0.34),
      selection: primary.withValues(alpha: 0.38),
    );
  }

  final Color primary;
  final Color onPrimary;
  final Color container;
  final Color onContainer;
  final Color onContainerSecondary;
  final Color mutedContainer;
  final Color onMutedContainer;
  final Color subtle;
  final Color outline;
  final Color selection;

  static ShellAccentPalette lerp(
    ShellAccentPalette first,
    ShellAccentPalette second,
    double t,
  ) {
    Color blend(Color a, Color b) => Color.lerp(a, b, t)!;
    return ShellAccentPalette._(
      primary: blend(first.primary, second.primary),
      onPrimary: blend(first.onPrimary, second.onPrimary),
      container: blend(first.container, second.container),
      onContainer: blend(first.onContainer, second.onContainer),
      onContainerSecondary: blend(
        first.onContainerSecondary,
        second.onContainerSecondary,
      ),
      mutedContainer: blend(first.mutedContainer, second.mutedContainer),
      onMutedContainer: blend(first.onMutedContainer, second.onMutedContainer),
      subtle: blend(first.subtle, second.subtle),
      outline: blend(first.outline, second.outline),
      selection: blend(first.selection, second.selection),
    );
  }
}

Color _tintedSurface(Color accent, ShellColorScheme colors, double amount) {
  return Color.alphaBlend(
    accent.withValues(alpha: amount),
    colors.surfaceContainerHigh.withValues(alpha: 1),
  );
}

ColorScheme _accentColorScheme(
  Color source,
  ShellColorScheme colors, [
  ShellAccentRule rule = ShellAccentRule.denial,
]) {
  final primary = rule.accent(source, colors);
  return ColorScheme.fromSeed(
    seedColor: source.withValues(alpha: 1),
    brightness: colors.brightness,
    surface: colors.background,
  ).copyWith(
    primary: primary,
    // A rule may ask for so little that the ink is the accent's own colour.
    onPrimary: switch (rule.onAccent(primary, colors)) {
      null => _contrastForeground(primary),
      final ink => shellInkOn(ink, [primary]),
    },
  );
}

Color _contrastForeground(Color background) {
  const dark = ShellMediaColors.darkness;
  const light = ShellMediaColors.contrastLight;
  final backgroundLuminance = background.computeLuminance();
  const darkLuminance = 0.0;
  const lightLuminance = 1.0;
  final darkContrast = _contrastRatio(backgroundLuminance, darkLuminance);
  final lightContrast = _contrastRatio(backgroundLuminance, lightLuminance);
  return darkContrast >= lightContrast ? dark : light;
}

double _contrastRatio(double first, double second) {
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

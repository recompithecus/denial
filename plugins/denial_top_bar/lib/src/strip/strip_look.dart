import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

/// The strip's sizes, inks and fills, every one from the theme's tokens for
/// the density of the surface: nothing on the strip or in its menus is a
/// literal of its own but [optionHeight].
class StripLook {
  StripLook.of(BuildContext context)
    : theme = context.shellTheme,
      density = ShellDensity.of(context),
      _base = DefaultTextStyle.of(context).style;

  final ShellThemeData theme;
  final ShellDensity density;
  final TextStyle _base;

  /// The design's floor for an option in a pointer's menu; one with larger
  /// text grows.
  static const double optionHeight = 38;

  ShellColorScheme get colors => theme.colors;
  late final ShellSpace space = theme.space(density);

  /// A glyph, a unit and a half, and a part that is one alone: the glyph
  /// with half a unit each side, so that two neighbours' contents are a unit
  /// apart.
  double get glyph => space.l;
  double get square => glyph + space.m;

  /// Between a glyph or a name and its value.
  double get gap => space.s;

  /// A menu's distance from the bar and from the output's edges.
  double get menuGap => space.s;

  /// Everything on the strip: the title step at the reading weight, with
  /// figures of one width.
  late final TextStyle text = _text(theme.type(density).title, regular: true);

  /// An option's name, which you act on.
  late final TextStyle option = _text(theme.type(density).title);

  /// Details and the line that names a menu's owner.
  late final TextStyle detail = _text(theme.type(density).body, regular: true);

  TextStyle _text(ShellTypeStep step, {bool regular = false}) => _base
      .merge(step.style)
      .copyWith(
        fontWeight: regular ? theme.tokens.type.regular : step.weight,
        fontFeatures: const [FontFeature.tabularFigures()],
        leadingDistribution: TextLeadingDistribution.even,
        color: colors.textPrimary,
        letterSpacing: 0,
      );

  /// The strip's own fill: opaque where the theme's tiers are, else as
  /// see-through as the user's panels.
  Color get ground => theme.surface(ShellSurfaceTier.ground);

  /// A menu's corners.
  double get radius => theme.baseRadius(density);

  /// Ink at [alpha], under a part whose own inks it leaves readable.
  Color _tint(double alpha) => theme.tintUnder(
    colors.textPrimary.withValues(alpha: alpha),
    [colors.textPrimary, colors.textSecondary],
    colors.panelBackground,
  );

  /// The pill behind a part or an option in state: pressed, picked or open,
  /// under a pointer. The keyboard's focus is lit as a press is and has a
  /// line in the second ink, never the accent: it is not a state that is on.
  Decoration? highlight({
    bool pressed = false,
    bool selected = false,
    bool hovered = false,
    bool focused = false,
  }) {
    final states = theme.tokens.states;
    final color = pressed
        ? _tint(states.veil)
        : selected
        ? theme.surface(ShellSurfaceTier.tier2)
        : hovered || focused
        ? _tint(states.hover)
        : null;
    if (color == null) return null;
    return theme.highlightFill(
      density,
      color: color,
      radius: radius,
      border: focused ? Border.all(color: colors.textSecondary) : null,
    );
  }
}

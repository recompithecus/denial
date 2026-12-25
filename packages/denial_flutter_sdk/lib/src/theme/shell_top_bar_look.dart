import 'package:flutter/widgets.dart';

import 'shell_density.dart';
import 'shell_state_style.dart';
import 'shell_theme.dart';
import 'shell_top_bar_tokens.dart';

/// What [ShellTopBarStyle.line] draws with, resolved from the theme: one
/// place for the bar, its menus and the tray's.
@immutable
class ShellTopBarLook {
  const ShellTopBarLook(this.theme);

  ShellTopBarLook.of(BuildContext context) : this(ShellTheme.of(context));

  final ShellThemeData theme;

  ShellTopBarTokens get bar => theme.tokens.topBar;

  /// Whether the theme draws the bar as one strip.
  bool get isLine => bar.style == ShellTopBarStyle.line;

  /// The strip and its menus.
  Color get ground => theme.surface(ShellSurfaceTier.ground);

  /// An item under the pointer, in focus or with its menu open.
  Color get lit => theme.surface(ShellSurfaceTier.tier1);

  /// The current workspace.
  Color get current => theme.surface(ShellSurfaceTier.tier2);

  /// A menu's corners.
  Radius get menuCorner =>
      Radius.circular(theme.baseRadius(ShellDensity.pointer));

  /// An item's corners, and a menu row's.
  Radius get itemCorner => Radius.circular(
    theme.tokens.radii.nested(theme.baseRadius(ShellDensity.pointer)),
  );

  BoxDecoration get menu => BoxDecoration(
    color: ground,
    borderRadius: BorderRadius.all(menuCorner),
    border: Border.all(color: theme.colors.hairline),
    boxShadow: [
      BoxShadow(
        color: theme.colors.shadow,
        blurRadius: theme.space(ShellDensity.pointer).xl,
        offset: Offset(0, theme.space(ShellDensity.pointer).m),
      ),
    ],
  );

  /// The bar's words: the body step in the second ink.
  TextStyle get words => _text(
    theme.type(ShellDensity.pointer).body.style,
    theme.colors.textSecondary,
  );

  /// Words that lead: the current workspace, a menu's song.
  TextStyle get strong => words.copyWith(
    color: theme.colors.textPrimary,
    fontWeight: theme.tokens.type.medium,
  );

  /// What a value belongs to: "CPU", a menu's heading.
  TextStyle get quiet => words.copyWith(color: theme.colors.textTertiary);

  /// The time.
  TextStyle get time =>
      theme.text.systemBarValue.copyWith(color: theme.colors.textPrimary);

  TextStyle _text(TextStyle style, Color color) => style.copyWith(
    color: color,
    fontFamily: theme.effectiveFontFamily.isEmpty
        ? null
        : theme.effectiveFontFamily,
    fontFeatures: const [FontFeature.tabularFigures()],
    leadingDistribution: TextLeadingDistribution.even,
  );
}

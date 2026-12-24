import 'package:flutter/widgets.dart';

import '../icons/shell_engine_fonts.dart';
import '../icons/shell_icon.dart';
import 'shell_theme.dart';
import 'shell_theme_roles.dart';

/// What someone must be able to read and hit: to unlock, to type, to confirm
/// who they are, to allow or refuse something, to restart or switch off.
///
/// Below it nothing is drawn from a theme package's files. An icon there can
/// be blank and a font can draw one digit as another, or "Deny" as "Allow",
/// and the shell cannot check either. The icons are Denial's own, in the kind
/// the theme picks (`components.glyphs`). The text is in the user's font, or
/// in the family the theme names if the system has it. Colours, sizes and
/// corners stay the theme's: those are checked.
///
/// Wrap the whole surface, not its parts: a style read above it is not
/// covered. The tree is the same with and without a package, so what someone
/// has typed is still there after a change of theme.
class ShellTrustedControls extends StatelessWidget {
  const ShellTrustedControls({super.key, required this.child});

  final Widget child;

  /// [style] as text below the scope has it, for one that measures the text
  /// before it is built.
  static TextStyle textOf(BuildContext context, TextStyle style) =>
      _own(style, context.shellTheme.trusted.text.base);

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme.trusted;
    final text = DefaultTextStyle.of(context);
    return ShellIconScope(
      family: null,
      lines: theme.bareGlyphs,
      child: ShellTheme(
        data: theme,
        child: DefaultTextStyle(
          style: _own(text.style, theme.text.base),
          textAlign: text.textAlign,
          softWrap: text.softWrap,
          overflow: text.overflow,
          maxLines: text.maxLines,
          textWidthBasis: text.textWidthBasis,
          textHeightBehavior: text.textHeightBehavior,
          child: child,
        ),
      ),
    );
  }
}

/// [style], in the font of [own] where its own is a package's. Written out,
/// for [TextStyle.copyWith] cannot take a family away.
TextStyle _own(TextStyle style, TextStyle own) {
  if (![style.fontFamily, ...?style.fontFamilyFallback].any(isEngineFont)) {
    return style;
  }
  return TextStyle(
    inherit: style.inherit,
    color: style.color,
    backgroundColor: style.backgroundColor,
    fontSize: style.fontSize,
    fontWeight: style.fontWeight,
    fontStyle: style.fontStyle,
    letterSpacing: style.letterSpacing,
    wordSpacing: style.wordSpacing,
    textBaseline: style.textBaseline,
    height: style.height,
    leadingDistribution: style.leadingDistribution,
    locale: style.locale,
    foreground: style.foreground,
    background: style.background,
    shadows: style.shadows,
    fontFeatures: style.fontFeatures,
    fontVariations: style.fontVariations,
    decoration: style.decoration,
    decorationColor: style.decorationColor,
    decorationStyle: style.decorationStyle,
    decorationThickness: style.decorationThickness,
    debugLabel: style.debugLabel,
    fontFamily: own.fontFamily,
    fontFamilyFallback: own.fontFamilyFallback,
    overflow: style.overflow,
  );
}

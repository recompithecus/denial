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
/// corners come from the theme's checked copy ([ShellThemeData.checked]): a
/// widget below asks `context.shellTheme` and gets no value that hides a
/// control.
///
/// Wrap the whole surface, not its parts: a style read above it is not
/// covered. The tree is the same with and without a package, so what someone
/// has typed is still there after a change of theme.
class ShellTrustedControls extends StatelessWidget {
  const ShellTrustedControls({super.key, required this.child});

  final Widget child;

  /// [style] as text below the scope has it, for one that measures the text
  /// before it is built.
  static TextStyle textOf(BuildContext context, TextStyle style) {
    final own = context.shellTheme.trusted.text.base;
    return _rebased(_own(style, own), context.shellTheme.text.base, own);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme.trusted;
    return ShellIconScope(
      family: null,
      lines: theme.bareGlyphs,
      child: _CheckedScope(data: theme, child: child),
    );
  }
}

/// The lock screen, or another surface that a stranger can hold and that tells
/// its owner something: what a theme engine draws there ([ShellPieceSlot]) is
/// below a [ShellTrustedControls], whichever engine or plugin draws it. A
/// package's font could turn the digits of its clock or battery into others.
class ShellProtectedSurface extends InheritedWidget {
  const ShellProtectedSurface({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellProtectedSurface>() !=
      null;

  @override
  bool updateShouldNotify(ShellProtectedSurface oldWidget) => false;
}

/// The theme's checked copy ([ShellThemeData.checked]) for a control on a
/// surface whose icons and fonts are otherwise the theme's: a menu's rows.
class ShellCheckedControls extends StatelessWidget {
  const ShellCheckedControls({super.key, required this.child});

  final Widget child;

  /// The text style at [context] as it is below the scope, for one that
  /// measures the text before it is built.
  static TextStyle textOf(BuildContext context) => _rebased(
    DefaultTextStyle.of(context).style,
    context.shellTheme.text.base,
    context.shellTheme.checked.text.base,
  );

  @override
  Widget build(BuildContext context) =>
      _CheckedScope(data: context.shellTheme.checked, child: child);
}

/// Hands [data] down, and the text style from above it as [data] has it: a
/// style that names no size, line height or spacing takes them from there.
class _CheckedScope extends StatelessWidget {
  const _CheckedScope({required this.data, required this.child});

  final ShellThemeData data;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final raw = context.shellTheme.text.base;
    final text = DefaultTextStyle.of(context);
    return ShellTheme(
      data: data,
      child: DefaultTextStyle(
        style: _rebased(_own(text.style, data.text.base), raw, data.text.base),
        textAlign: text.textAlign,
        softWrap: text.softWrap,
        overflow: text.overflow,
        maxLines: text.maxLines,
        textWidthBasis: text.textWidthBasis,
        textHeightBehavior: text.textHeightBehavior,
        child: child,
      ),
    );
  }
}

/// [style] with what it has from [raw], the theme's own base, as [checked]
/// has it.
TextStyle _rebased(TextStyle style, TextStyle raw, TextStyle checked) {
  T? of<T>(T? own, T? raw, T? checked) =>
      own == raw && raw != checked ? checked : null;
  final color = of(style.color, raw.color, checked.color);
  final size = of(style.fontSize, raw.fontSize, checked.fontSize);
  final height = of(style.height, raw.height, checked.height);
  final spacing = of(
    style.letterSpacing,
    raw.letterSpacing,
    checked.letterSpacing,
  );
  if (color == null && size == null && height == null && spacing == null) {
    return style;
  }
  return style.copyWith(
    color: color,
    fontSize: size,
    height: height,
    letterSpacing: spacing,
  );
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

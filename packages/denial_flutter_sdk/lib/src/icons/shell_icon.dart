import 'package:flutter/widgets.dart';

import 'shell_icon_family.dart';
import 'shell_line_icons.dart';

/// The theme's icons for what is below; without one, or with none in it,
/// [ShellIcon] is Flutter's [Icon].
class ShellIconScope extends InheritedWidget {
  const ShellIconScope({
    super.key,
    required this.family,
    this.lines = false,
    required super.child,
  });

  final ShellIconFamily? family;

  /// Whether an icon the [family] does not draw is Denial's own line icon,
  /// where there is one ([shellLineIconOf]), rather than its Material glyph.
  final bool lines;

  static ShellIconFamily? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellIconScope>()?.family;

  static bool _linesOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellIconScope>()?.lines ??
      false;

  @override
  bool updateShouldNotify(ShellIconScope oldWidget) =>
      !identical(family, oldWidget.family) || lines != oldWidget.lines;
}

/// An [Icon] whose drawing the theme may replace. The theme's is found by
/// what [icon] means ([ShellIconMeanings]).
class ShellIcon extends StatelessWidget {
  const ShellIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final glyph = icon == null ? null : ShellIconScope.of(context)?.of(icon);
    if (glyph == null) {
      final line = icon != null && ShellIconScope._linesOf(context)
          ? shellLineIconOf(icon)
          : null;
      if (line != null) {
        final theme = IconTheme.of(context);
        return Semantics(
          label: semanticLabel,
          child: ShellLineIcon(
            line,
            size: size ?? theme.size ?? kDefaultFontSize,
            color: color ?? theme.color!,
          ),
        );
      }
      return Icon(icon, size: size, color: color, semanticLabel: semanticLabel);
    }
    return _Glyph(
      glyph,
      size: size,
      color: color,
      semanticLabel: semanticLabel,
      // As [Icon] turns the ones that point along the text.
      turned:
          icon!.matchTextDirection &&
          Directionality.of(context) == TextDirection.rtl,
    );
  }
}

/// The theme's icon for [meaning], where Denial draws [orElse] of its own
/// rather than a glyph of a font.
class ShellMeaningIcon extends StatelessWidget {
  const ShellMeaningIcon(
    this.meaning, {
    super.key,
    this.on = false,
    required this.size,
    required this.color,
    required this.orElse,
  });

  /// A name in `theme_icons/meanings.json`.
  final String meaning;
  final bool on;
  final double size;
  final Color color;
  final Widget orElse;

  @override
  Widget build(BuildContext context) {
    final glyph = ShellIconScope.of(context)?.glyph(meaning, on: on);
    return glyph == null ? orElse : _Glyph(glyph, size: size, color: color);
  }
}

/// Lays [glyph] out as [Icon] does its own.
class _Glyph extends StatelessWidget {
  const _Glyph(
    this.glyph, {
    required this.size,
    required this.color,
    this.semanticLabel,
    this.turned = false,
  });

  final ShellIconGlyph glyph;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final bool turned;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? kDefaultFontSize;
    final opacity = theme.opacity ?? 1;
    var ink = color ?? theme.color!;
    if (opacity != 1) ink = ink.withValues(alpha: ink.a * opacity);
    Widget part(int index) => RichText(
      overflow: TextOverflow.visible,
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: glyph.parts[index].character,
        style: glyph.style(index, side, ink),
      ),
    );
    Widget drawn = glyph.parts.length == 1
        ? part(0)
        : Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [for (var i = 0; i < glyph.parts.length; i++) part(i)],
          );
    if (turned) drawn = Transform.flip(flipX: true, child: drawn);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: side,
          child: Center(child: drawn),
        ),
      ),
    );
  }
}

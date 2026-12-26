import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import 'system_tray_laid_out.dart' show laidOutTrayGround;

/// Material clips a menu to its shape, and with it the theme's shadow that
/// [_MenuShape] paints round it. A menu's rows stay inside it anyway.
Clip desktopMenuClip(BuildContext context) =>
    context.floatingShadow().isEmpty ? Clip.antiAlias : Clip.none;

/// The panel of the desktop's menus, on a screen [viewHeight] high. [laidOut]:
/// as the theme's floating panel, for a tray the top bar lays out.
MenuStyle desktopMenuStyle(
  BuildContext context, {
  required double viewHeight,
  bool laidOut = false,
}) {
  final theme = context.shellTheme;
  final density = ShellDensity.of(context);
  final shadows = theme.floatingShadow(density);
  // Material's own shadow until the theme has one, and the accent's line
  // until the theme has a hairline.
  final themed = theme.tokens.elevation;
  final space = theme.space(density);
  return MenuStyle(
    backgroundColor: WidgetStatePropertyAll<Color>(
      laidOut
          ? laidOutTrayGround(theme)
          : theme.veiled(context.shellColors.panelBackgroundBottom),
    ),
    shadowColor: WidgetStatePropertyAll<Color>(context.shellColors.shadow),
    surfaceTintColor: WidgetStatePropertyAll<Color>(
      ShellMediaColors.transparentDark,
    ),
    elevation: WidgetStatePropertyAll<double>(themed.shadow == null ? 14 : 0),
    padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(vertical: laidOut ? space.panelPad : 4),
    ),
    minimumSize: WidgetStatePropertyAll<Size>(Size(164, 0)),
    maximumSize: WidgetStatePropertyAll<Size>(
      Size(320, (viewHeight - 16).clamp(120, 560).toDouble()),
    ),
    side: WidgetStatePropertyAll<BorderSide>(
      themed.hairline == null
          ? BorderSide(color: theme.accentPalette.outline, width: 1)
          : theme.floatingSide(density),
    ),
    shape: WidgetStatePropertyAll<OutlinedBorder>(
      _MenuShape(
        borderRadius: laidOut
            ? BorderRadius.circular(theme.baseRadius(density))
            : theme.outerBorderRadius(10),
        shadows: shadows,
      ),
    ),
    visualDensity: VisualDensity.compact,
  );
}

/// A row of the desktop's menus.
ButtonStyle desktopMenuButtonStyle(
  BuildContext context, {
  bool destructive = false,
}) {
  final accent = ShellTheme.of(context).accentPalette;
  Color fill(Set<WidgetState> states) =>
      states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)
      ? accent.subtle
      : ShellMediaColors.transparentDark;
  Color ink(Set<WidgetState> states, Color own) => context.shellTheme.inkOn(
    own,
    [context.shellColors.panelBackgroundBottom, fill(states)],
  );
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
      if (states.contains(WidgetState.disabled)) {
        return context.shellColors.textTertiary;
      }
      return ink(
        states,
        destructive
            ? context.shellColors.performanceBad
            : context.shellColors.textPrimary,
      );
    }),
    iconColor: WidgetStateProperty.resolveWith<Color>((states) {
      if (states.contains(WidgetState.disabled)) {
        return context.shellColors.textTertiary;
      }
      return ink(
        states,
        destructive
            ? context.shellColors.performanceBad
            : context.shellColors.textSecondary,
      );
    }),
    backgroundColor: WidgetStateProperty.resolveWith<Color>(fill),
    overlayColor: WidgetStatePropertyAll<Color>(
      ShellMediaColors.transparentDark,
    ),
    textStyle: WidgetStatePropertyAll<TextStyle>(
      TextStyle(
        // A button's style replaces the one its text would inherit, and with
        // it the family that the user or the theme chose.
        fontFamily: context.shellTheme.paintedFontFamily,
        fontFamilyFallback: ShellText.fallbackFontFamilies,
        fontSize: 12,
        height: 1.25,
        leadingDistribution: TextLeadingDistribution.even,
        fontWeight: FontWeight.w500,
        decoration: TextDecoration.none,
      ),
    ),
    padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: 10),
    ),
    minimumSize: WidgetStatePropertyAll<Size>(Size(164, 28)),
    maximumSize: WidgetStatePropertyAll<Size>(Size(320, 28)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
    shape: WidgetStatePropertyAll<OutlinedBorder>(
      desktopMenuRowShape(context.shellTheme, ShellDensity.of(context)),
    ),
    alignment: AlignmentDirectional.centerStart,
  );
}

/// A highlighted entry's shape: the row, or the theme's pill inside it.
OutlinedBorder desktopMenuRowShape(
  ShellThemeData theme,
  ShellDensity density, {
  double? radius,
}) {
  final inset = theme.highlightInset(density);
  final row = radius ?? theme.scaledRadius(6);
  return inset == 0
      ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(row))
      : ShellPillBorder(
          inset: inset,
          radius: theme.tokens.radii.highlight(row, inset),
        );
}

/// A menu's shape with the theme's shadow round it: Material draws only
/// shadows of its own kind.
class _MenuShape extends RoundedRectangleBorder {
  const _MenuShape({super.side, super.borderRadius, this.shadows = const []});

  final List<BoxShadow> shadows;

  @override
  _MenuShape copyWith({BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      _MenuShape(
        side: side ?? this.side,
        borderRadius: borderRadius ?? this.borderRadius,
        shadows: shadows,
      );

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final shape = borderRadius.resolve(textDirection).toRRect(rect);
    paintSurfaceShadows(canvas, shape, shadows);
    super.paint(canvas, rect, textDirection: textDirection);
  }

  @override
  bool operator ==(Object other) =>
      other is _MenuShape &&
      other.side == side &&
      other.borderRadius == borderRadius &&
      listEquals(other.shadows, shadows);

  @override
  int get hashCode => Object.hash(side, borderRadius, Object.hashAll(shadows));
}

/// The name on a row of the desktop's menus.
class DesktopMenuLabel extends StatelessWidget {
  const DesktopMenuLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textHeightBehavior: const TextHeightBehavior(
          applyHeightToFirstAscent: true,
          applyHeightToLastDescent: true,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
    );
  }
}

/// The line between groups of rows in the desktop's menus.
class DesktopMenuDivider extends StatelessWidget {
  const DesktopMenuDivider({super.key, this.laidOut = false});

  /// In a menu that is the theme's floating panel.
  final bool laidOut;

  @override
  Widget build(BuildContext context) {
    if (laidOut) {
      final space = context.shellTheme.space(ShellDensity.of(context));
      return Divider(
        height: space.panelPad * 2 + 1,
        thickness: 1,
        color: context.shellColors.hairline,
      );
    }
    return Divider(
      height: 1,
      thickness: 1,
      indent: 6,
      endIndent: 6,
      color: context.shellColors.hairlineSoft,
    );
  }
}

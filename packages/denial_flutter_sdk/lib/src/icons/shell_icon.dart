import 'package:flutter/widgets.dart';

import 'shell_icon_drawing.dart';
import 'shell_icon_family.dart';

/// The theme's icons for what is below; without one, or with none in it,
/// [ShellIcon] is Flutter's [Icon].
class ShellIconScope extends InheritedWidget {
  const ShellIconScope({super.key, required this.family, required super.child});

  final ShellIconFamily? family;

  static ShellIconFamily? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellIconScope>()?.family;

  @override
  bool updateShouldNotify(ShellIconScope oldWidget) =>
      !identical(family, oldWidget.family);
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
    final family = ShellIconScope.of(context);
    final drawing = icon == null ? null : family?.of(icon!);
    if (drawing == null) {
      return Icon(icon, size: size, color: color, semanticLabel: semanticLabel);
    }
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 14;
    final ink = color ?? theme.color!;
    final opacity = theme.opacity ?? 1;
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(side),
          painter: _DrawingPainter(
            drawing,
            opacity == 1 ? ink : ink.withValues(alpha: ink.a * opacity),
            side,
            family!.stroke,
            // As [Icon] turns the ones that point along the text.
            icon!.matchTextDirection &&
                Directionality.of(context) == TextDirection.rtl,
          ),
        ),
      ),
    );
  }
}

class _DrawingPainter extends CustomPainter {
  const _DrawingPainter(
    this.drawing,
    this.color,
    this.side,
    this.stroke,
    this.mirrored,
  );

  final ShellIconDrawing drawing;
  final Color color;

  /// The icon's own size: a parent that forces a larger box, as a round
  /// button does, gets it in the middle, as [Icon] is.
  final double side;
  final double stroke;
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate((size.width - side) / 2, (size.height - side) / 2);
    if (mirrored) {
      canvas
        ..translate(side, 0)
        ..scale(-1, 1);
    }
    drawing.paint(canvas, side, color, strokeWidth: stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DrawingPainter old) =>
      !identical(old.drawing, drawing) ||
      old.color != color ||
      old.side != side ||
      old.stroke != stroke ||
      old.mirrored != mirrored;
}

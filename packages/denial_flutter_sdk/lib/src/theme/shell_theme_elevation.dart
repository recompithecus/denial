import 'package:flutter/widgets.dart';

import 'shell_density.dart';
import 'shell_surface_shadow.dart';
import 'shell_theme.dart';

/// How a theme draws what floats ([ShellElevationTokens]) and what is
/// highlighted. A floating surface takes its outline and shadow from here,
/// never a literal.
extension ShellThemeElevation on ShellThemeData {
  /// The outline of a floating surface; null draws none.
  BoxBorder? floatingBorder(ShellDensity density) {
    final side = floatingSide(density);
    return side == BorderSide.none ? null : Border.fromBorderSide(side);
  }

  BorderSide floatingSide(ShellDensity density) {
    final hairline = tokens.elevation.hairline?.of(density);
    if (hairline == null) return BorderSide(color: colors.hairline);
    if (hairline.width == 0) return BorderSide.none;
    return BorderSide(
      color: colors.hairline.withValues(alpha: hairline.alpha),
      width: hairline.width,
    );
  }

  /// The shadow under a floating surface: the theme's, else the surface's
  /// [own] as Denial has it. For a [ShellSurfaceDecoration], or
  /// [paintSurfaceShadows].
  List<BoxShadow> floatingShadow(
    ShellDensity density, {
    List<BoxShadow> own = const [],
  }) => _themed(density) ?? own;

  /// The shadow under a card in flow.
  List<BoxShadow> flowShadow(ShellDensity density) =>
      tokens.elevation.inFlowShadows ? _themed(density) ?? const [] : const [];

  List<BoxShadow>? _themed(ShellDensity density) {
    final shadow = tokens.elevation.shadow?.of(density);
    if (shadow == null) return null;
    if (shadow.alpha == 0) return const [];
    return [
      ShellSurfaceShadow(
        color: const Color(0xff000000).withValues(alpha: shadow.alpha),
        offset: shadow.offset,
        blurRadius: shadow.blur,
      ),
    ];
  }

  /// The fill of a row that is pressed, hovered or picked: a pill that
  /// stands [ShellThemeData.highlightInset] in from the row on every side,
  /// its corners following the row's [radius]. Without an inset it fills the
  /// row, with [border] round it.
  Decoration highlightFill(
    ShellDensity density, {
    required Color color,
    required double radius,
    BoxBorder? border,
  }) {
    final inset = highlightInset(density);
    if (inset == 0) {
      return BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: border,
      );
    }
    return ShapeDecoration(
      color: color,
      shape: ShellPillBorder(
        inset: inset,
        radius: tokens.radii.highlight(radius, inset),
        side: border is Border ? border.top : BorderSide.none,
      ),
    );
  }
}

/// [ShellThemeElevation] for the surface at a context, by its own density.
extension ShellElevationBuildContext on BuildContext {
  BoxBorder? get floatingBorder =>
      shellTheme.floatingBorder(ShellDensity.of(this));

  List<BoxShadow> floatingShadow({List<BoxShadow> own = const []}) =>
      shellTheme.floatingShadow(ShellDensity.of(this), own: own);
}

/// A rounded rectangle [inset] in from the box it is painted for.
class ShellPillBorder extends OutlinedBorder {
  const ShellPillBorder({
    required this.inset,
    required this.radius,
    super.side,
  });

  final double inset;
  final double radius;

  RRect _pill(Rect rect, [double within = 0]) => RRect.fromRectAndRadius(
    rect.deflate(inset + within),
    Radius.circular((radius - within).clamp(0.0, double.infinity)),
  );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_pill(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_pill(rect, side.strokeInset));

  @override
  bool get preferPaintInterior => true;

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) => canvas.drawRRect(_pill(rect), paint);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawRRect(_pill(rect, side.width / 2), side.toPaint());
  }

  @override
  ShellPillBorder copyWith({BorderSide? side}) =>
      ShellPillBorder(inset: inset, radius: radius, side: side ?? this.side);

  @override
  ShellPillBorder scale(double t) => ShellPillBorder(
    inset: inset * t,
    radius: radius * t,
    side: side.scale(t),
  );

  @override
  bool operator ==(Object other) =>
      other is ShellPillBorder &&
      other.inset == inset &&
      other.radius == radius &&
      other.side == side;

  @override
  int get hashCode => Object.hash(inset, radius, side);
}

/// The theme's shadow round [child], a surface that has none of its own in
/// Denial. It adds nothing without a theme's.
///
/// It goes outside whatever clips the surface to its shape (a
/// `ShellBackdropBlur`, a `FadeSnapshot`), which would cut the shadow off.
class ShellFloating extends StatelessWidget {
  const ShellFloating({
    super.key,
    required this.borderRadius,
    this.opacity = kAlwaysCompleteAnimation,
    this.inFlow = false,
    required this.child,
  });

  final BorderRadius borderRadius;

  /// The surface's own fade, which the shadow follows.
  final Animation<double> opacity;

  /// Whether it is a card in a list or panel, which casts a shadow only
  /// where the theme says so.
  final bool inFlow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shadows = inFlow
        ? context.shellTheme.flowShadow(ShellDensity.of(context))
        : context.floatingShadow();
    if (shadows.isEmpty) return child;
    return AnimatedBuilder(
      animation: opacity,
      builder: (context, child) => DecoratedBox(
        decoration: ShellSurfaceDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            for (final shadow in shadows) shadow.faded(opacity.value),
          ],
        ),
        child: child,
      ),
      child: child,
    );
  }
}

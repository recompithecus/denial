import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

/// A theme's shadow round a surface, which may be glass: it is painted
/// outside the surface only ([paintSurfaceShadows]), or it would darken what
/// shows through. [BlurStyle.outer] is no help: it leaves out the shadow's
/// own shape, and the offset has moved that, so a bare band would follow the
/// surface's edge.
///
/// In a plain [BoxDecoration] it is an ordinary shadow, which is right
/// under an opaque surface; [ShellSurfaceDecoration] suits any.
class ShellSurfaceShadow extends BoxShadow {
  const ShellSurfaceShadow({super.color, super.offset, super.blurRadius});
}

/// How a shadow follows its surface's fade.
extension ShellShadowFade on BoxShadow {
  BoxShadow faded(double opacity) {
    final color = this.color.withValues(alpha: this.color.a * opacity);
    return this is ShellSurfaceShadow
        ? ShellSurfaceShadow(
            color: color,
            offset: offset,
            blurRadius: blurRadius,
          )
        : BoxShadow(
            color: color,
            offset: offset,
            blurRadius: blurRadius,
            spreadRadius: spreadRadius,
            blurStyle: blurStyle,
          );
  }
}

/// Paints [shadows] for a surface of [shape], before the surface: a theme's
/// clipped to the outside of it, a surface's own as it is.
///
/// A path clip and an ordinary blur both stay on the engine's direct path, up
/// to a deviation of 24 device pixels (a blur radius of 40 at scale 1, of 20
/// at scale 2). A wider one is rasterized with its surface into a retained
/// slice, as Denial's own menu shadow is.
void paintSurfaceShadows(Canvas canvas, RRect shape, List<BoxShadow> shadows) {
  for (final shadow in shadows) {
    final clipped = shadow is ShellSurfaceShadow;
    if (clipped) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shadowReach(shape.outerRect, [shadow]))
          ..addRRect(shape),
      );
    }
    canvas.drawRRect(
      shape.shift(shadow.offset).inflate(shadow.spreadRadius),
      shadow.toPaint(),
    );
    if (clipped) canvas.restore();
  }
}

/// [surface] and all that [shadows] darken round it. A blur fades out over
/// three of its deviations, near twice its radius.
Rect shadowReach(Rect surface, List<BoxShadow> shadows) => shadows.fold(
  surface,
  (reach, shadow) => reach.expandToInclude(
    surface
        .shift(shadow.offset)
        .inflate(shadow.spreadRadius + 3 * shadow.blurSigma),
  ),
);

/// A clip at a surface's own edge, for one that slides or grows in, with
/// room for [shadows] as far as it has come: all of it at [progress] 1.
class ShellShadowRoom extends CustomClipper<Rect> {
  const ShellShadowRoom(this.shadows, this.progress);

  final List<BoxShadow> shadows;
  final double progress;

  @override
  Rect getClip(Size size) {
    final surface = Offset.zero & size;
    return Rect.lerp(surface, shadowReach(surface, shadows), progress)!;
  }

  @override
  bool shouldReclip(ShellShadowRoom oldClipper) =>
      oldClipper.progress != progress ||
      !listEquals(oldClipper.shadows, shadows);
}

/// The decoration of a surface that casts `floatingShadow` or `flowShadow`:
/// a [BoxDecoration] that paints a [ShellSurfaceShadow] outside itself.
/// With any other shadow, or none, it is that [BoxDecoration].
class ShellSurfaceDecoration extends BoxDecoration {
  const ShellSurfaceDecoration({
    super.color,
    super.gradient,
    super.border,
    BorderRadius super.borderRadius = BorderRadius.zero,
    super.boxShadow,
  });

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) {
    final shadows = boxShadow;
    if (shadows == null || !shadows.any((s) => s is ShellSurfaceShadow)) {
      return super.createBoxPainter(onChanged);
    }
    return _SurfacePainter(
      shadows,
      borderRadius! as BorderRadius,
      BoxDecoration(
        color: color,
        gradient: gradient,
        border: border,
        borderRadius: borderRadius,
      ).createBoxPainter(onChanged),
    );
  }
}

class _SurfacePainter extends BoxPainter {
  _SurfacePainter(this.shadows, this.borderRadius, this.surface);

  final List<BoxShadow> shadows;
  final BorderRadius borderRadius;
  final BoxPainter surface;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    paintSurfaceShadows(canvas, borderRadius.toRRect(rect), shadows);
    surface.paint(canvas, offset, configuration);
  }

  @override
  void dispose() {
    surface.dispose();
    super.dispose();
  }
}

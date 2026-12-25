part of 'system_tray_module.dart';

/// A highlighted entry's shape: the row, or the theme's pill inside it.
OutlinedBorder _rowShape(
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
class _TrayMenuShape extends RoundedRectangleBorder {
  const _TrayMenuShape({
    super.side,
    super.borderRadius,
    this.shadows = const [],
  });

  final List<BoxShadow> shadows;

  @override
  _TrayMenuShape copyWith({
    BorderSide? side,
    BorderRadiusGeometry? borderRadius,
  }) => _TrayMenuShape(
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
      other is _TrayMenuShape &&
      other.side == side &&
      other.borderRadius == borderRadius &&
      listEquals(other.shadows, shadows);

  @override
  int get hashCode => Object.hash(side, borderRadius, Object.hashAll(shadows));
}

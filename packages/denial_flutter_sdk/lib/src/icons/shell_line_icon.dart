import 'package:flutter/widgets.dart';

import 'shell_icon_drawing.dart';
import 'shell_icon_meanings.dart';
import 'shell_line_drawings.dart';

/// Denial's own line icon that means what [icon] does. Ask [draws] first.
///
/// It is filled, as a theme's icons are, and not stroked: Denial's Vulkan
/// renderer rasterizes a slice that strokes a path.
class ShellLineIcon extends StatelessWidget {
  const ShellLineIcon(
    this.icon, {
    super.key,
    required this.size,
    required this.color,
  });

  final IconData icon;
  final double size;
  final Color color;

  static ShellIconDrawing? _drawing(IconData icon) {
    final entry = ShellIconMeanings.of(icon);
    if (entry == null) return null;
    return shellLineDrawing(entry.on ? '${entry.meaning}.on' : entry.meaning);
  }

  /// Whether there is one; without, [icon] is its Material glyph in every
  /// theme.
  static bool draws(IconData icon) => _drawing(icon) != null;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    // As [Icon] is: a parent that sets another size gives it room, and
    // leaves the drawing as large as it was asked for.
    child: Center(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _LinePainter(
            _drawing(icon)!,
            color,
            // As [Icon] turns the ones that point along the text.
            turned:
                icon.matchTextDirection &&
                Directionality.maybeOf(context) == TextDirection.rtl,
          ),
        ),
      ),
    ),
  );
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.drawing, this.color, {required this.turned});

  final ShellIconDrawing drawing;
  final Color color;
  final bool turned;

  /// What each drawing covers; there are a few dozen at most.
  static final Map<ShellIconDrawing, List<(double, Path)>> _covered = {};

  @override
  void paint(Canvas canvas, Size size) {
    final parts = _covered[drawing] ??= [
      for (final (:opacity, :outlines) in drawing.outlines(shellLineStroke))
        (
          opacity,
          outlines.fold(
            Path(),
            (path, outline) => path..addPolygon(outline, true),
          ),
        ),
    ];
    if (turned) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    canvas.scale(size.width / ShellIconDrawing.grid);
    for (final (opacity, path) in parts) {
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: color.a * opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) =>
      !identical(oldDelegate.drawing, drawing) ||
      oldDelegate.color != color ||
      oldDelegate.turned != turned;
}

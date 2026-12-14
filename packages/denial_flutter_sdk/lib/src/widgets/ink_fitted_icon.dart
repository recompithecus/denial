import 'package:flutter/widgets.dart';

/// Where a glyph's ink lies in its em square, as fractions of the icon size
/// measured from the top start corner.
///
/// Material icons draw at different sizes inside the same square: at one
/// icon size the full Wi-Fi fan is 0.63 of the square tall and the
/// three-bar fan 0.69. Rows that line icons up by their drawn height use
/// these bounds instead of the square.
@immutable
class GlyphInk {
  const GlyphInk(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
}

/// Draws [icon] so its ink is [height] tall, in a box exactly the size of
/// the ink: a row of these boxes spaces and centres the drawn marks, not
/// their em squares.
class InkFittedIcon extends StatelessWidget {
  const InkFittedIcon({
    super.key,
    required this.icon,
    required this.ink,
    required this.height,
    this.color,
  });

  final IconData icon;
  final GlyphInk ink;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final size = height / ink.height;
    return SizedBox(
      width: size * ink.width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -size * ink.left,
            top: -size * ink.top,
            width: size,
            height: size,
            child: Icon(icon, size: size, color: color),
          ),
        ],
      ),
    );
  }
}

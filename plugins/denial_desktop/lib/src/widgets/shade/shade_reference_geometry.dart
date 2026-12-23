import 'package:flutter/widgets.dart';

// The reference device renders its 1220 px-wide panel at Android's configured
// 480 dpi density, which is exactly 406 2/3 dp.
const double colorOsReferenceShortSide = 1220 / 3;

/// The largest scale of a landscape shade: its columns stay phone-sized
/// beside Denial's native text however large the screen is.
const double colorOsLandscapeMaxScale = 1.25;

/// Maps a viewport to the shared shade reference geometry. A portrait shade
/// spans the width; a landscape one is two phone-wide columns.
double colorOsShadeScaleForViewport(Size size) {
  final shortSide = size.shortestSide;
  if (!shortSide.isFinite || shortSide <= 0) return 1;
  final scale = shortSide / colorOsReferenceShortSide;
  return size.width > size.height
      ? (scale < colorOsLandscapeMaxScale ? scale : colorOsLandscapeMaxScale)
      : scale;
}

/// Separates ColorOS layout geometry from Denial's native text and glyph size.
///
/// Tile frames and spacing use [scale]. Text and icons use [inverseScale] so
/// the enclosing geometry transform does not enlarge their painted content.
class ShadeReferenceGeometry extends InheritedWidget {
  const ShadeReferenceGeometry({
    super.key,
    required this.scale,
    required super.child,
  });

  final double scale;

  /// A landscape shade's columns and tiles against a phone's.
  static const double landscapeGrowth = 1.5;

  /// Both pages use the same corners in reference units, before the
  /// viewport scales the grid and notification cards together.
  static const double cardRadius = 20;

  static double scaleOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ShadeReferenceGeometry>()
          ?.scale ??
      1;

  static double inverseScaleOf(BuildContext context) => 1 / scaleOf(context);

  static double tileIconScaleOf(BuildContext context) =>
      1.25 * inverseScaleOf(context);

  @override
  bool updateShouldNotify(ShadeReferenceGeometry oldWidget) =>
      scale != oldWidget.scale;
}

/// The status-bar clock grows into the open shade's header and carries the
/// date beneath it. Sizes are logical pixels; both shade pages reserve the
/// same block below the status row.
abstract final class ShadeHeaderClock {
  /// The status-bar clock's font size; its line height is the font size.
  static const double fontSize = 18.15;

  /// The clock's font size in the open shade's header.
  static const double expandedFontSize = 66;
  static const double expandedScale = expandedFontSize / fontSize;
  static const double dateGap = 12;
  static const double dateFontSize = 26;
  static const double blockHeight = expandedFontSize + dateGap + dateFontSize;

  /// Start edge of the expanded block, in reference units, so the clock
  /// lines up with the quick-settings tiles.
  static const double inset = 28;

  /// Reference-unit gap between the status row and the header block.
  static const double statusGap = 12;

  /// Reference-unit width of the quick-settings header actions at the end
  /// of the block: three round buttons and the gaps between them.
  static const double actionsWidth = 36.0 * 3 + 12 * 2;

  /// Reference-unit space kept between the clock or date and the actions.
  static const double actionsGap = 12;

  /// The width, in logical pixels, that the grown clock and the date may
  /// take in a header [width] wide: from the clock's start inset to
  /// [actionsGap] before the actions. [scale] is the shade's reference
  /// scale and [endPadding] the view padding on the actions' side. The
  /// actions are controls and keep their size; the clock and the date are
  /// readouts and shrink to fit this room.
  static double room({
    required double width,
    required double scale,
    double endPadding = 0,
  }) {
    final reserved = (inset * 2 + actionsWidth + actionsGap) * scale;
    final room = width - endPadding - reserved;
    return room > 0 ? room : 0;
  }
}

EdgeInsets _divideInsets(EdgeInsets insets, double divisor) => EdgeInsets.only(
  left: insets.left / divisor,
  top: insets.top / divisor,
  right: insets.right / divisor,
  bottom: insets.bottom / divisor,
);

/// The shade and its dialogs live in separate overlay layers. Give both the
/// same reference units while keeping text and glyphs at their native size.
class ShadeReferenceViewport extends StatelessWidget {
  const ShadeReferenceViewport({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final scale = colorOsShadeScaleForViewport(viewport);
        final referenceSize = Size(
          viewport.width / scale,
          viewport.height / scale,
        );
        final media = MediaQuery.of(context);
        final referenceMedia = media.copyWith(
          size: referenceSize,
          devicePixelRatio: media.devicePixelRatio * scale,
          textScaler: TextScaler.linear(media.textScaler.scale(1) / scale),
          padding: _divideInsets(media.padding, scale),
          viewPadding: _divideInsets(media.viewPadding, scale),
          viewInsets: _divideInsets(media.viewInsets, scale),
          systemGestureInsets: _divideInsets(media.systemGestureInsets, scale),
        );
        // The reference box is laid out at its own size, also when it is
        // larger than the viewport (a scale below 1), and then drawn to fill
        // the viewport exactly.
        return ClipRect(
          child: SizedBox.fromSize(
            size: viewport,
            child: FittedBox(
              fit: BoxFit.fill,
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: referenceSize,
                child: MediaQuery(
                  data: referenceMedia,
                  child: ShadeReferenceGeometry(scale: scale, child: child),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

/// The post-capture preview card's size and place: one pure function of the
/// output, the capture's shape and the region it took (denialwm/denial#442).
/// Every value is in the output's logical pixels and is a guess until it is
/// measured on the phone; the approved mock-up (`card.js`) is the reference.
abstract final class ScreenshotPreviewMetrics {
  /// The thumbnail's long side.
  static const double thumbnailLong = 120;

  /// The thumbnail's short side never gets thinner than this; the image is
  /// letterboxed inside it.
  static const double thumbnailShortMinimum = 40;

  /// A tall scrolling capture shows its top, cropped to this width/height.
  static const double tallestThumbnail = 1 / 3;

  /// A capture smaller than half the slot shows in a box this size, at
  /// [tinyMaximumZoom] at most, so a 40×20 region does not blur to 120 wide.
  static const double tinyBox = 64;
  static const double tinyMaximumZoom = 2;

  /// The thumbnail's corner before the interface roundness, as the region
  /// selection's (`screenshot_selection_layer.dart`).
  static const double thumbnailRadius = 8;

  static const double padding = 12;
  static const double thumbnailGap = 4;
  static const double columnWidth = 108;
  static const double columnEndPadding = 4;

  /// A row is as tall as a notification's action
  /// (`MobileNotificationMetrics.actionHeight`); the widgets assert it.
  static const double rowHeight = 48;
  static const int rows = 3;
  static const double columnHeight = rowHeight * rows;

  /// A recording's length on its thumbnail: this far from the corner, in
  /// figures a notification's time would use.
  static const double lengthInset = 4;
  static const double lengthRadius = 4;
  static const double lengthFontSize = 11;

  /// A row's icon and its label's size.
  static const double rowIcon = 20;
  static const double labelFontSize = 15;

  /// From the phone's left edge, and above its gesture area: a banner's
  /// margin (`MobileNotificationMetrics.horizontalMargin`).
  static const double phoneMargin = 16;

  /// The phone's bottom gesture area the card keeps clear of.
  static const double phoneGestureArea = 24;

  /// "Screenshot deleted" with Undo, aligned to the card's bottom corner:
  /// a row and [columnEndPadding] above and below it.
  static const Size deletedSize = Size(260, rowHeight + 2 * columnEndPadding);
}

/// Which way the card leaves: toward the side it is anchored to.
enum ScreenshotPreviewSide { left, center, right }

/// Which end of the notification column the card sits at.
enum ScreenshotPreviewEnd { top, bottom }

/// How the capture sits in the thumbnail's slot.
enum ScreenshotThumbnailFit {
  /// The whole image fills the slot.
  fill,

  /// The image keeps its shape inside the slot, on a control fill.
  letterbox,

  /// The slot shows the image's top, cropped to [ScreenshotPreviewMetrics.tallestThumbnail].
  top,

  /// A small capture, centred at its own size (up to 2×) on a control fill.
  boxed,
}

/// The thumbnail slot and the part of the image that fills it.
class ScreenshotThumbnail {
  const ScreenshotThumbnail({
    required this.size,
    required this.fit,
    required this.image,
  });

  /// Computes the thumbnail for a capture of [pixelSize] at [scale] image
  /// pixels per logical pixel.
  factory ScreenshotThumbnail.of(Size pixelSize, double scale) {
    const long = ScreenshotPreviewMetrics.thumbnailLong;
    const thin = ScreenshotPreviewMetrics.thumbnailShortMinimum;
    final safeScale = scale.isFinite && scale > 0 ? scale : 1.0;
    final w = math.max(1.0, pixelSize.width);
    final h = math.max(1.0, pixelSize.height);
    final logical = Size(w / safeScale, h / safeScale);
    if (long / logical.longestSide > ScreenshotPreviewMetrics.tinyMaximumZoom) {
      const box = ScreenshotPreviewMetrics.tinyBox;
      final zoom = math.min(
        ScreenshotPreviewMetrics.tinyMaximumZoom,
        math.min(box / logical.width, box / logical.height),
      );
      final shown = logical * zoom;
      return ScreenshotThumbnail(
        size: const Size(box, box),
        fit: ScreenshotThumbnailFit.boxed,
        image: Rect.fromLTWH(
          (box - shown.width) / 2,
          (box - shown.height) / 2,
          shown.width,
          shown.height,
        ),
      );
    }
    final aspect = w / h;
    if (h >= w) {
      if (aspect < ScreenshotPreviewMetrics.tallestThumbnail) {
        final width = math.max(
          thin,
          long * ScreenshotPreviewMetrics.tallestThumbnail,
        );
        // The image fills the slot's width and runs past its bottom.
        return ScreenshotThumbnail(
          size: Size(width, long),
          fit: ScreenshotThumbnailFit.top,
          image: Rect.fromLTWH(0, 0, width, width / aspect),
        );
      }
      return _fitted(Size(long * aspect, long), aspect);
    }
    return _fitted(Size(long, long / aspect), aspect);
  }

  static ScreenshotThumbnail _fitted(Size natural, double aspect) {
    const thin = ScreenshotPreviewMetrics.thumbnailShortMinimum;
    final slot = Size(
      math.max(thin, natural.width),
      math.max(thin, natural.height),
    );
    if (slot == natural) {
      return ScreenshotThumbnail(
        size: slot,
        fit: ScreenshotThumbnailFit.fill,
        image: Offset.zero & slot,
      );
    }
    return ScreenshotThumbnail(
      size: slot,
      fit: ScreenshotThumbnailFit.letterbox,
      image: Rect.fromCenter(
        center: slot.center(Offset.zero),
        width: natural.width,
        height: natural.height,
      ),
    );
  }

  /// The slot, at the card's padding.
  final Size size;
  final ScreenshotThumbnailFit fit;

  /// Where the image is drawn, relative to the slot; it may run past it.
  final Rect image;
}

/// Everything the card's layout depends on, in the output's logical pixels.
class ScreenshotPreviewPlace {
  const ScreenshotPreviewPlace.phone({
    required this.output,
    this.safeArea = const ScreenshotPreviewInsets(),
  }) : phone = true,
       side = ScreenshotPreviewSide.left,
       end = ScreenshotPreviewEnd.bottom,
       margin = ScreenshotPreviewMetrics.phoneMargin,
       region = null;

  const ScreenshotPreviewPlace.desk({
    required this.output,
    required this.side,
    required this.end,
    required this.margin,
    this.region,
  }) : phone = false,
       safeArea = const ScreenshotPreviewInsets();

  final Size output;
  final bool phone;
  final ScreenshotPreviewSide side;
  final ScreenshotPreviewEnd end;
  final double margin;

  /// What a region capture took, relative to the output.
  final Rect? region;
  final ScreenshotPreviewInsets safeArea;
}

/// The left and bottom safe-area insets the phone card keeps clear of.
class ScreenshotPreviewInsets {
  const ScreenshotPreviewInsets({this.left = 0, this.bottom = 0});

  final double left;
  final double bottom;
}

/// The card's layout for one capture.
class ScreenshotPreviewLayout {
  const ScreenshotPreviewLayout({
    required this.card,
    required this.thumbnail,
    required this.thumbnailSlot,
    required this.column,
    required this.side,
    required this.end,
    required this.deleted,
    this.grown,
  });

  /// The card, relative to the output.
  final Rect card;
  final ScreenshotThumbnail thumbnail;

  /// The thumbnail and the Edit/Share/Delete column, relative to the card.
  final Rect thumbnailSlot;
  final Rect column;

  /// The side the card is anchored to, which it leaves toward.
  final ScreenshotPreviewSide side;
  final ScreenshotPreviewEnd end;

  /// "Screenshot deleted", relative to the output.
  final Rect deleted;

  /// The grown card's parts when private details were found; [column] is
  /// then unused.
  final ScreenshotPreviewGrown? grown;
}

/// The grown card (private details found): where its words and rows go,
/// relative to the card (`private_details_plan.dart` decides).
class ScreenshotPreviewGrown {
  const ScreenshotPreviewGrown({
    required this.words,
    required this.rows,
    required this.hide,
    required this.top,
    required this.rowsInGrid,
  });

  /// The words with Not now (or Undo). Beside the thumbnail it is the
  /// whole column, and the rows follow the words in it: [rows] is null.
  /// With [top], the words take the full width above and the rows stand
  /// beside the thumbnail in [rows].
  final Rect words;
  final Rect? rows;

  /// Hide's full-width button under the rest; null once hidden.
  final Rect? hide;

  /// Narrow: the words go across the top.
  final bool top;

  /// Short: the three rows go side by side.
  final bool rowsInGrid;
}

/// Lays the card out for [thumbnail] at [place].
ScreenshotPreviewLayout planScreenshotPreview(
  ScreenshotThumbnail thumbnail,
  ScreenshotPreviewPlace place,
) {
  const m = ScreenshotPreviewMetrics.padding;
  final thumb = thumbnail.size;
  final size = Size(
    m +
        thumb.width +
        ScreenshotPreviewMetrics.thumbnailGap +
        ScreenshotPreviewMetrics.columnWidth +
        ScreenshotPreviewMetrics.columnEndPadding,
    math.max(thumb.height, ScreenshotPreviewMetrics.columnHeight) + 2 * m,
  );
  final (:card, :side, :deleted) = anchorScreenshotPreview(place, size);
  return ScreenshotPreviewLayout(
    card: card,
    thumbnail: thumbnail,
    thumbnailSlot: Rect.fromLTWH(
      m,
      (size.height - thumb.height) / 2,
      thumb.width,
      thumb.height,
    ),
    column: Rect.fromLTWH(
      m + thumb.width + ScreenshotPreviewMetrics.thumbnailGap,
      (size.height - ScreenshotPreviewMetrics.columnHeight) / 2,
      ScreenshotPreviewMetrics.columnWidth,
      ScreenshotPreviewMetrics.columnHeight,
    ),
    side: side,
    end: place.end,
    deleted: deleted,
  );
}

/// Where a card of [size] sits at [place]: its rect, the side it is anchored
/// to (a region under it sends it to the other corner) and "Screenshot
/// deleted" at its bottom corner, all relative to the output.
({Rect card, ScreenshotPreviewSide side, Rect deleted}) anchorScreenshotPreview(
  ScreenshotPreviewPlace place,
  Size size,
) {
  final margin = place.margin.isFinite
      ? place.margin.clamp(0.0, 128.0).toDouble()
      : 0.0;
  var side = place.side;
  var card = _cardAt(place, side, size, margin);
  final region = place.region;
  if (!place.phone && region != null && region.overlaps(card)) {
    side = side == ScreenshotPreviewSide.left
        ? ScreenshotPreviewSide.right
        : ScreenshotPreviewSide.left;
    card = _cardAt(place, side, size, margin);
  }
  final deletedSize = ScreenshotPreviewMetrics.deletedSize;
  final deletedLeft = switch (side) {
    ScreenshotPreviewSide.right => card.right - deletedSize.width,
    ScreenshotPreviewSide.center => card.center.dx - deletedSize.width / 2,
    ScreenshotPreviewSide.left => card.left,
  };
  final deletedTop = place.end == ScreenshotPreviewEnd.bottom
      ? card.bottom - deletedSize.height
      : card.top;
  return (
    card: card,
    side: side,
    deleted: Offset(deletedLeft, deletedTop) & deletedSize,
  );
}

Rect _cardAt(
  ScreenshotPreviewPlace place,
  ScreenshotPreviewSide side,
  Size size,
  double margin,
) {
  final output = place.output;
  if (place.phone) {
    return Offset(
          place.safeArea.left + margin,
          output.height -
              place.safeArea.bottom -
              ScreenshotPreviewMetrics.phoneGestureArea -
              margin -
              size.height,
        ) &
        size;
  }
  final left = switch (side) {
    ScreenshotPreviewSide.left => margin,
    ScreenshotPreviewSide.center => (output.width - size.width) / 2,
    ScreenshotPreviewSide.right => output.width - margin - size.width,
  };
  final top = place.end == ScreenshotPreviewEnd.bottom
      ? output.height - margin - size.height
      : margin;
  return Offset(left, top) & size;
}

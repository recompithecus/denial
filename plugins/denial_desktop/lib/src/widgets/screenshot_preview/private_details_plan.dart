import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'screenshot_preview_plan.dart';

/// The grown card's sizes: the approved mock's `cardPlan`
/// (auto-private-info-check mock, `js/plan.js`), ported as it is. Units are
/// the output's logical pixels; every threshold is a guess until measured
/// on asama.
abstract final class PrivateDetailsMetrics {
  /// The card stops growing: phone and desk.
  static const double maxWidth = 460;
  static const double maxWidthDesk = 560;

  /// The thumbnail's height as a share of the screen's, and its cap.
  static const double thumbnailShare = 0.26;
  static const double thumbnailMax = 300;

  /// The words-and-rows column never gets thinner than this; two rows side
  /// by side need [gridSideMinimum].
  static const double sideMinimum = 250;
  static const double gridSideMinimum = 240;

  /// Under this card width the words go across the top.
  static const double topBelowWidth = 380;

  /// The card covers at most this share of the screen's height.
  static const double heightShareMax = 0.42;

  /// The title with two lines of kinds, Not now beside the title.
  static const double header = 72;

  /// Hide, Review, Share, Delete.
  static const int rows = 4;

  /// Between the thumbnail and the column, and between the words and the
  /// rows.
  static const double gap = 8;
  static const double wordsGap = 6;

  /// Narrow: the thumbnail beside the rows leaves the rows this much.
  static const double topRowsWidth = 140;

  /// The thumbnail never shows the capture past this zoom, so a small
  /// region does not blur (the compact card's rule).
  static const double maximumZoom = ScreenshotPreviewMetrics.tinyMaximumZoom;
}

/// The grown card for a capture of [logical] size (its logical pixels) at
/// [place]: `cardPlan` in the mock.
ScreenshotPreviewLayout planPrivateDetails(
  Size logical,
  ScreenshotPreviewPlace place,
) {
  const pad = ScreenshotPreviewMetrics.padding;
  const row = ScreenshotPreviewMetrics.rowHeight;
  const gap = PrivateDetailsMetrics.gap;
  const header = PrivateDetailsMetrics.header;
  final output = place.output;
  final margin = place.margin.isFinite ? math.max(0.0, place.margin) : 0.0;
  final cardWidth = math.max(
    0.0,
    math.min(
      output.width - 2 * margin - (place.phone ? place.safeArea.left : 0),
      place.phone
          ? PrivateDetailsMetrics.maxWidth
          : PrivateDetailsMetrics.maxWidthDesk,
    ),
  );
  const rows = PrivateDetailsMetrics.rows * row;
  final maxCardHeight = (output.height * PrivateDetailsMetrics.heightShareMax)
      .floorToDouble();
  final top = cardWidth < PrivateDetailsMetrics.topBelowWidth;
  final rowsInGrid = !top && header + rows + 2 * pad > maxCardHeight;
  final sideMinimum = rowsInGrid
      ? PrivateDetailsMetrics.gridSideMinimum
      : PrivateDetailsMetrics.sideMinimum;
  final double boxHeight;
  final double boxWidth;
  if (top) {
    boxHeight = rows;
    boxWidth = cardWidth - 2 * pad - gap - PrivateDetailsMetrics.topRowsWidth;
  } else {
    final column = rowsInGrid ? header + 2 * row : header + rows;
    boxHeight = math.min(
      math.min(
        math.max(
          (output.height * PrivateDetailsMetrics.thumbnailShare)
              .roundToDouble(),
          column,
        ),
        PrivateDetailsMetrics.thumbnailMax,
      ),
      maxCardHeight - 2 * pad,
    );
    boxWidth = cardWidth - 2 * pad - gap - sideMinimum;
  }
  final thumb = _fit(
    logical,
    Size(math.max(1, boxWidth), math.max(1, boxHeight)),
  );
  final double cardHeight;
  final Rect slot;
  final Rect words;
  Rect? rowsRect;
  if (top) {
    final body = math.max(thumb.height, rows);
    cardHeight = 2 * pad + header + gap + body;
    slot = Offset(pad, pad + header + gap) & thumb;
    words = Rect.fromLTWH(pad, pad, cardWidth - 2 * pad, header);
    rowsRect = Rect.fromLTRB(
      slot.right + gap,
      slot.top,
      cardWidth - pad,
      slot.top + rows,
    );
  } else {
    final side =
        header + PrivateDetailsMetrics.wordsGap + (rowsInGrid ? 2 * row : rows);
    cardHeight = 2 * pad + math.max(thumb.height, side);
    slot = const Offset(pad, pad) & thumb;
    words = Rect.fromLTRB(
      slot.right + gap,
      pad,
      cardWidth - pad,
      cardHeight - pad,
    );
  }
  final size = Size(cardWidth, cardHeight);
  final (:card, :side, :deleted) = anchorScreenshotPreview(place, size);
  return ScreenshotPreviewLayout(
    card: card,
    thumbnail: ScreenshotThumbnail(
      size: thumb,
      fit: ScreenshotThumbnailFit.fill,
      image: Offset.zero & thumb,
    ),
    thumbnailSlot: slot,
    column: words,
    side: side,
    end: place.end,
    deleted: deleted,
    grown: ScreenshotPreviewGrown(
      words: words,
      rows: rowsRect,
      top: top,
      rowsInGrid: rowsInGrid,
    ),
  );
}

/// The capture keeps its shape inside [box], as large as fits, never past
/// [PrivateDetailsMetrics.maximumZoom].
Size _fit(Size logical, Size box) {
  final width = math.max(1.0, logical.width);
  final height = math.max(1.0, logical.height);
  final aspect = width / height;
  var s = math.min(box.width / aspect, box.height);
  s = math.min(s, height * PrivateDetailsMetrics.maximumZoom);
  return Size((s * aspect).roundToDouble(), s.roundToDouble());
}

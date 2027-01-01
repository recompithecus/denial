import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'screenshot_preview_plan.dart';

/// The grown card's sizes: the approved mock's `cardPlan` after round 2
/// (auto-private-info-check mock, `js/plan.js`; Hide is its own button),
/// ported as it is. Units are the output's logical pixels; every threshold
/// is a guess until measured on asama.
abstract final class PrivateDetailsMetrics {
  /// The card stops growing; from [wideFrom] lp of screen it takes the
  /// desk's width. The screen's width decides, not the shell.
  static const double maxWidth = 460;
  static const double maxWidthWide = 560;
  static const double wideFrom = 760;

  /// The thumbnail's height as a share of the screen's, and its cap.
  static const double thumbnailShare = 0.22;
  static const double thumbnailMax = 260;

  /// The words-and-rows column never gets thinner than this; three rows
  /// side by side need [gridSideMinimum]; under [topBelowWidth] the rows
  /// beside the thumbnail keep [topSideMinimum].
  static const double sideMinimum = 250;
  static const double gridSideMinimum = 330;
  static const double topSideMinimum = 150;

  /// Under this card width the words go across the top.
  static const double topBelowWidth = 380;

  /// The card covers at most this share of the screen's height.
  static const double heightShareMax = 0.42;

  /// The title with two lines of kinds, Not now beside the title.
  static const double header = 72;

  /// Review, Share, Delete; Hide stands apart.
  static const int rows = 3;

  /// Hide: a full-width button, set [hideGap] below the rest.
  static const double hideHeight = 56;
  static const double hideGap = 12;

  /// Between the thumbnail and the column; under the words across the top.
  static const double gap = 8;

  /// Between the words and the rows in the column.
  static const double wordsGap = 6;

  /// The thumbnail never shows the capture past this zoom, so a small
  /// region does not blur (the compact card's rule).
  static const double maximumZoom = ScreenshotPreviewMetrics.tinyMaximumZoom;
}

/// The grown card for a capture of [logical] size (its logical pixels) at
/// [place]: `cardPlan` in the mock. Once [hidden], Hide's button is gone
/// and the card is that much shorter.
///
/// [wordsHeight] is the words' measured height at the width this plan
/// gives them (null: the mock's 72-lp budget). The card's structure and
/// the thumbnail are decided on the budget, as the mock does; the words
/// then take their own height, as the mock's text does.
ScreenshotPreviewLayout planPrivateDetails(
  Size logical,
  ScreenshotPreviewPlace place, {
  bool hidden = false,
  double? wordsHeight,
}) {
  const pad = ScreenshotPreviewMetrics.padding;
  const row = ScreenshotPreviewMetrics.rowHeight;
  const gap = PrivateDetailsMetrics.gap;
  const header = PrivateDetailsMetrics.header;
  const rows = PrivateDetailsMetrics.rows * row;
  const hide = PrivateDetailsMetrics.hideHeight + PrivateDetailsMetrics.hideGap;
  final output = place.output;
  final margin = place.margin.isFinite ? math.max(0.0, place.margin) : 0.0;
  final cardWidth = math.max(
    0.0,
    math.min(
      output.width - 2 * margin - (place.phone ? place.safeArea.left : 0),
      output.width >= PrivateDetailsMetrics.wideFrom
          ? PrivateDetailsMetrics.maxWidthWide
          : PrivateDetailsMetrics.maxWidth,
    ),
  );
  final maxCardHeight = (output.height * PrivateDetailsMetrics.heightShareMax)
      .floorToDouble();
  final top = cardWidth < PrivateDetailsMetrics.topBelowWidth;
  // Short: the words, three stacked rows and Hide pass the height cap, so
  // the rows go side by side (reflow spends the plentiful width).
  final rowsInGrid = header + rows + hide + 2 * pad > maxCardHeight;
  final sideMinimum = rowsInGrid
      ? PrivateDetailsMetrics.gridSideMinimum
      : top
      ? PrivateDetailsMetrics.topSideMinimum
      : PrivateDetailsMetrics.sideMinimum;
  final rowsHeight = rowsInGrid ? row : rows;
  final column = top ? rowsHeight : header + rowsHeight;
  final room = maxCardHeight - 2 * pad - hide - (top ? header + gap : 0);
  final boxHeight = math.min(
    math.min(
      math.max(
        (output.height * PrivateDetailsMetrics.thumbnailShare).roundToDouble(),
        column,
      ),
      PrivateDetailsMetrics.thumbnailMax,
    ),
    room,
  );
  final boxWidth = cardWidth - 2 * pad - gap - sideMinimum;
  final thumb = _fit(
    logical,
    Size(math.max(1, boxWidth), math.max(1, boxHeight)),
  );
  final wordsTall = wordsHeight ?? header;
  final bodyTop = top ? pad + wordsTall + gap : pad;
  final body = top
      ? math.max(thumb.height, rowsHeight)
      : math.max(
          thumb.height,
          wordsTall + PrivateDetailsMetrics.wordsGap + rowsHeight,
        );
  final slot = Offset(pad, bodyTop) & thumb;
  final words = top
      ? Rect.fromLTWH(pad, pad, cardWidth - 2 * pad, wordsTall)
      : Rect.fromLTRB(slot.right + gap, pad, cardWidth - pad, pad + body);
  final rowsRect = top
      ? Rect.fromLTRB(
          slot.right + gap,
          bodyTop,
          cardWidth - pad,
          bodyTop + rowsHeight,
        )
      : null;
  final hideRect = hidden
      ? null
      : Rect.fromLTWH(
          pad,
          bodyTop + body + PrivateDetailsMetrics.hideGap,
          cardWidth - 2 * pad,
          PrivateDetailsMetrics.hideHeight,
        );
  final size = Size(cardWidth, bodyTop + body + (hidden ? 0 : hide) + pad);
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
      hide: hideRect,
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

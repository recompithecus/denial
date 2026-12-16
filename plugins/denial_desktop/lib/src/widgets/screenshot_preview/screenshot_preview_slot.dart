import 'dart:ui' show Rect, Size;

import 'package:denial_flutter_sdk/models.dart' show ShellPopupPlacement;

import 'screenshot_preview_plan.dart';
import 'screenshot_preview_state.dart';

/// The card on a desk: the notification column's anchor and margin, at the
/// column's corner-most slot.
ScreenshotPreviewPlace deskPreviewPlace(
  ShellPopupPlacement placement,
  Size output, {
  Rect? region,
}) => ScreenshotPreviewPlace.desk(
  output: output,
  side: switch (placement.anchor.horizontal) {
    < 0 => ScreenshotPreviewSide.left,
    > 0 => ScreenshotPreviewSide.right,
    _ => ScreenshotPreviewSide.center,
  },
  end: placement.anchor.vertical < 0
      ? ScreenshotPreviewEnd.top
      : ScreenshotPreviewEnd.bottom,
  margin: placement.margin,
  region: region,
);

/// The capture the card shows, whatever it is doing; null with no card.
ScreenshotCapture? shownCapture(ScreenshotPreviewState state) =>
    switch (state) {
      ScreenshotPreviewShown(:final capture) ||
      ScreenshotPreviewLeaving(:final capture) ||
      ScreenshotPreviewDeleted(:final capture) => capture,
      ScreenshotPreviewEditing(:final capture, handingOff: true) => capture,
      _ => null,
    };

/// [capture]'s region on an output at [outputRect], in the shell's units
/// there; null for the whole screen.
Rect? regionOnOutput(
  ScreenshotCapture capture,
  Rect outputRect,
  double shellScale,
) {
  if (!capture.region) return null;
  final local = capture.shown.shift(-outputRect.topLeft);
  return Rect.fromLTRB(
    local.left / shellScale,
    local.top / shellScale,
    local.right / shellScale,
    local.bottom / shellScale,
  );
}

/// How far the notification column on a desk output moves away from its
/// corner, so banners stack above the card: zero when the card is elsewhere
/// or took the other corner.
double screenshotPreviewColumnInset(
  ScreenshotPreviewState state, {
  required int? monitorId,
  required Rect outputRect,
  required double shellScale,
  required ShellPopupPlacement placement,
}) {
  final capture = shownCapture(state);
  if (capture == null ||
      (capture.monitorId != null && capture.monitorId != monitorId)) {
    return 0;
  }
  final place = deskPreviewPlace(
    placement,
    outputRect.size / shellScale,
    region: regionOnOutput(capture, outputRect, shellScale),
  );
  final layout = planScreenshotPreview(
    ScreenshotThumbnail.of(capture.pixelSize, capture.scale),
    place,
  );
  if (layout.side != place.side) return 0;
  final height = state is ScreenshotPreviewDeleted
      ? layout.deleted.height
      : layout.card.height;
  // The column's own margin, as the gap between the card and a banner.
  return height + place.margin.clamp(0.0, 128.0).toDouble();
}

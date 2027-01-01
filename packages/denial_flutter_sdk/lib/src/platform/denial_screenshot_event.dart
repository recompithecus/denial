import 'package:denial_wire_protocol/denial_denial.wire_generated.dart' as wire;

/// What deniald says about a screenshot besides the region selection.
sealed class DenialScreenshotEvent {
  const DenialScreenshotEvent();
}

/// A screenshot waits for the shell to take its overlays out of the way.
/// Answer with `DenialBridge.screenshotPrepared(requestId)`; deniald takes
/// the screen as it is after a short wait without an answer.
final class DenialScreenshotPending extends DenialScreenshotEvent {
  const DenialScreenshotPending(this.requestId);

  final int requestId;
}

/// A screenshot was written to disk.
final class DenialScreenshotSaved extends DenialScreenshotEvent {
  const DenialScreenshotSaved({
    required this.path,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.scale,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.clipboardItemId,
    required this.monitorId,
    required this.region,
  });

  /// Absolute path of the PNG.
  final String path;

  /// What it shows, in scene logical pixels.
  final double left;
  final double top;
  final double width;
  final double height;

  /// Image pixels per logical pixel.
  final double scale;
  final int pixelWidth;
  final int pixelHeight;

  /// The clipboard history item that holds the image, if one does.
  final int? clipboardItemId;

  /// The selection's output for a region; null for the whole screen.
  final int? monitorId;

  /// Taken from a region selection rather than the whole screen.
  final bool region;
}

/// The screenshot event [action] carries, or null when it carries none or
/// one the shell could not use.
DenialScreenshotEvent? decodeScreenshotEvent(
  int requestId,
  wire.ShellAction action,
) {
  switch (action.action) {
    case wire.ShellActionKind.ScreenshotPending:
      return requestId > 0 ? DenialScreenshotPending(requestId) : null;
    case wire.ShellActionKind.ScreenshotSaved:
      return _decodeSaved(action);
    default:
      return null;
  }
}

DenialScreenshotSaved? _decodeSaved(wire.ShellAction action) {
  final screenshot = action.screenshot;
  final path = screenshot?.path;
  final rect = screenshot?.rect;
  if (screenshot == null ||
      path == null ||
      !path.startsWith('/') ||
      rect == null) {
    return null;
  }
  final geometry = [rect.x, rect.y, rect.width, rect.height, screenshot.scale];
  if (geometry.any((value) => !value.isFinite) ||
      rect.width <= 0 ||
      rect.height <= 0 ||
      screenshot.scale <= 0 ||
      screenshot.pixelWidth <= 0 ||
      screenshot.pixelHeight <= 0) {
    return null;
  }
  return DenialScreenshotSaved(
    path: path,
    left: rect.x,
    top: rect.y,
    width: rect.width,
    height: rect.height,
    scale: screenshot.scale,
    pixelWidth: screenshot.pixelWidth,
    pixelHeight: screenshot.pixelHeight,
    clipboardItemId: screenshot.clipboardItemId > 0
        ? screenshot.clipboardItemId
        : null,
    monitorId: action.hasMonitorId && action.monitorId >= 0
        ? action.monitorId
        : null,
    region: screenshot.region,
  );
}

import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'markup_editor.dart';
import 'screenshot_preview_timer.dart';

/// One screenshot the card shows.
class ScreenshotCapture {
  const ScreenshotCapture({
    required this.serial,
    required this.path,
    required this.bytes,
    required this.shown,
    required this.scale,
    required this.pixelSize,
    required this.clipboardItemId,
    required this.monitorId,
    required this.region,
    required this.fresh,
  });

  /// Tells captures apart, an edit of one included.
  final int serial;

  /// Absolute path of the PNG, and its bytes as last read or kept.
  final String path;
  final Uint8List bytes;

  /// What it shows, in scene logical pixels.
  final Rect shown;

  /// Image pixels per logical pixel.
  final double scale;
  final Size pixelSize;

  /// The clipboard history item that holds the unedited capture, if any.
  final int? clipboardItemId;

  /// The output a region came from; null for the whole screen.
  final int? monitorId;
  final bool region;

  /// Made by deniald for this card, so the editor may overwrite it.
  final bool fresh;

  /// The capture after the editor saved [saved] over it or beside it.
  ScreenshotCapture edited(
    MarkupSaved saved, {
    required int serial,
    required Uint8List bytes,
    required Size pixelSize,
  }) => ScreenshotCapture(
    serial: serial,
    path: saved.path,
    bytes: bytes,
    shown: shown,
    scale: scale,
    pixelSize: pixelSize,
    // The original's item: a redaction removes it, Delete removes it too.
    clipboardItemId: saved.redacted ? null : clipboardItemId,
    monitorId: monitorId,
    region: region,
    fresh: fresh && saved.path == path,
  );
}

/// Where the card's thumbnail comes from when it appears.
enum ScreenshotPreviewEntry {
  /// From what was captured.
  captured,

  /// From the editor's image, after a saved edit.
  edited,

  /// From its own slot: Undo brings the card back where it was.
  undone,
}

/// What the card is doing.
sealed class ScreenshotPreviewState {
  const ScreenshotPreviewState();

  /// Whether something of the card is on screen, which a screenshot must
  /// not contain.
  bool get visible;
}

/// No card.
final class ScreenshotPreviewHidden extends ScreenshotPreviewState {
  const ScreenshotPreviewHidden();

  @override
  bool get visible => false;
}

/// The card with Edit, Share and Delete.
final class ScreenshotPreviewShown extends ScreenshotPreviewState {
  const ScreenshotPreviewShown(
    this.capture,
    this.timer, {
    this.entry = ScreenshotPreviewEntry.captured,
  });

  final ScreenshotCapture capture;
  final ScreenshotPreviewTimer timer;

  final ScreenshotPreviewEntry entry;

  @override
  bool get visible => true;
}

/// The card slides out toward its side: its time ran out.
final class ScreenshotPreviewLeaving extends ScreenshotPreviewState {
  const ScreenshotPreviewLeaving(this.capture);

  final ScreenshotCapture capture;

  @override
  bool get visible => true;
}

/// "Screenshot deleted" with Undo. The bytes stay until it leaves.
final class ScreenshotPreviewDeleted extends ScreenshotPreviewState {
  const ScreenshotPreviewDeleted(this.capture, {required this.until});

  final ScreenshotCapture capture;
  final Duration until;

  /// How long Undo stays.
  static const Duration undoTime = Duration(seconds: 4);

  @override
  bool get visible => true;
}

/// The editor is open on [capture]; the card waits for its result.
final class ScreenshotPreviewEditing extends ScreenshotPreviewState {
  const ScreenshotPreviewEditing(this.capture, {required this.handingOff});

  final ScreenshotCapture capture;

  /// The card stays where it is until the editor's window shows, which
  /// grows the image from the thumbnail's place (`--from`).
  final bool handingOff;

  /// How long the card waits for the editor's window at most.
  static const Duration handOffTime = Duration(milliseconds: 1500);

  @override
  bool get visible => handingOff;
}

/// The card's transitions. Pure: the controller does the file, clipboard
/// and editor work and feeds its outcome in here.
abstract final class ScreenshotPreviewMachine {
  /// A new capture replaces whatever the card showed.
  static ScreenshotPreviewState captured(
    ScreenshotCapture capture,
    Duration now,
  ) => ScreenshotPreviewShown(capture, ScreenshotPreviewTimer.start(now));

  /// A finger or the pointer is on the card.
  static ScreenshotPreviewState hold(
    ScreenshotPreviewState state,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewShown(:final capture, :final timer, :final entry) =>
      ScreenshotPreviewShown(capture, timer.hold(now), entry: entry),
    _ => state,
  };

  static ScreenshotPreviewState release(
    ScreenshotPreviewState state,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewShown(:final capture, :final timer, :final entry) =>
      ScreenshotPreviewShown(capture, timer.release(now), entry: entry),
    _ => state,
  };

  /// The clock moved to [now]: time runs out for the card or for Undo.
  static ScreenshotPreviewState tick(
    ScreenshotPreviewState state,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewShown(:final capture, :final timer)
        when !timer.held && timer.remaining(now) == Duration.zero =>
      ScreenshotPreviewLeaving(capture),
    ScreenshotPreviewDeleted(:final until) when now >= until =>
      const ScreenshotPreviewHidden(),
    _ => state,
  };

  /// Swiped off screen; the file stays.
  static ScreenshotPreviewState swiped(ScreenshotPreviewState state) =>
      switch (state) {
        ScreenshotPreviewShown() ||
        ScreenshotPreviewDeleted() => const ScreenshotPreviewHidden(),
        _ => state,
      };

  /// The leaving card is off screen.
  static ScreenshotPreviewState left(ScreenshotPreviewState state) =>
      state is ScreenshotPreviewLeaving
      ? const ScreenshotPreviewHidden()
      : state;

  /// The file is deleted; its bytes stay for Undo.
  static ScreenshotPreviewState deleted(
    ScreenshotPreviewState state,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewShown(:final capture) => ScreenshotPreviewDeleted(
      capture,
      until: now + ScreenshotPreviewDeleted.undoTime,
    ),
    _ => state,
  };

  /// The file is back.
  static ScreenshotPreviewState undone(
    ScreenshotPreviewState state,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewDeleted(:final capture) => ScreenshotPreviewShown(
      capture,
      ScreenshotPreviewTimer.start(now),
      entry: ScreenshotPreviewEntry.undone,
    ),
    _ => state,
  };

  static ScreenshotPreviewState editing(ScreenshotPreviewState state) =>
      switch (state) {
        ScreenshotPreviewShown(:final capture) => ScreenshotPreviewEditing(
          capture,
          handingOff: true,
        ),
        _ => state,
      };

  /// The editor's window is up, or did not come in time: the card goes.
  static ScreenshotPreviewState handedOff(ScreenshotPreviewState state) =>
      switch (state) {
        ScreenshotPreviewEditing(:final capture, handingOff: true) =>
          ScreenshotPreviewEditing(capture, handingOff: false),
        _ => state,
      };

  /// The editor ended. A saved edit brings the card back unless another
  /// capture's card took its place meanwhile.
  static ScreenshotPreviewState edited(
    ScreenshotPreviewState state,
    ScreenshotCapture original,
    ScreenshotCapture? result,
    Duration now,
  ) {
    final waiting =
        state is ScreenshotPreviewEditing &&
        state.capture.serial == original.serial;
    if (!waiting && state is! ScreenshotPreviewHidden) return state;
    if (result == null) {
      return waiting ? const ScreenshotPreviewHidden() : state;
    }
    return ScreenshotPreviewShown(
      result,
      ScreenshotPreviewTimer.start(now),
      entry: ScreenshotPreviewEntry.edited,
    );
  }

  /// A screenshot is about to be taken: the card leaves the screen at
  /// once, and a deleted capture stays deleted.
  static ScreenshotPreviewState cleared(ScreenshotPreviewState state) =>
      switch (state) {
        ScreenshotPreviewShown() ||
        ScreenshotPreviewLeaving() ||
        ScreenshotPreviewDeleted() => const ScreenshotPreviewHidden(),
        ScreenshotPreviewEditing() => handedOff(state),
        _ => state,
      };
}

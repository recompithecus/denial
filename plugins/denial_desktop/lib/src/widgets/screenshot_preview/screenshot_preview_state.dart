import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'markup_editor.dart';
import 'private_details.dart';
import 'screenshot_preview_timer.dart';

/// What a capture is: a still, or a recording of the screen.
enum CaptureKind { screenshot, recording }

/// One capture the card shows: a screenshot, or a screen recording.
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
    this.kind = CaptureKind.screenshot,
    this.length,
    this.privateDetails,
  });

  /// Tells captures apart, an edit of one included.
  final int serial;

  final CaptureKind kind;

  /// Absolute path of the file. [bytes] is the image the card draws: a
  /// screenshot's own PNG as last read or kept, or a recording's first
  /// frame, empty when none could be read.
  final String path;
  final Uint8List bytes;

  /// How long a recording plays, when known.
  final Duration? length;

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

  /// What `denial-redact` found in it, and whether Hide ran; null when
  /// nothing was found or the check did not run.
  final PrivateDetails? privateDetails;

  /// How long its card stays: longer with finds to read.
  Duration get shownFor => privateDetails == null
      ? ScreenshotPreviewTimer.shown
      : ScreenshotPreviewTimer.withFinds;

  /// This capture with [details], and the file's [bytes] and clipboard item
  /// as they are after Hide or Undo. The serial stays: the card does not
  /// enter again.
  ScreenshotCapture withDetails(
    PrivateDetails? details, {
    required int? clipboardItemId,
    Uint8List? bytes,
  }) => ScreenshotCapture(
    serial: serial,
    path: path,
    bytes: bytes ?? this.bytes,
    shown: shown,
    scale: scale,
    pixelSize: pixelSize,
    clipboardItemId: clipboardItemId,
    monitorId: monitorId,
    region: region,
    fresh: fresh,
    kind: kind,
    length: length,
    privateDetails: details,
  );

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
    kind: kind,
    length: length,
  );

  /// The recording after the editor saved it as [path], with its new first
  /// frame and length.
  ScreenshotCapture editedRecording({
    required int serial,
    required String path,
    required Uint8List bytes,
    required Size pixelSize,
    required Duration? length,
  }) => ScreenshotCapture(
    serial: serial,
    path: path,
    bytes: bytes,
    shown: shown,
    scale: scale,
    pixelSize: pixelSize,
    clipboardItemId: null,
    monitorId: monitorId,
    region: region,
    fresh: fresh && path == this.path,
    kind: kind,
    length: length,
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

  /// The whole card slides in from its side: a recording is a span of time,
  /// and the screen at the moment it stops is not it.
  slid,
}

/// Something that went wrong, said where the card would be.
enum PreviewNotice {
  /// A recording did not start, or ended without a video.
  recordingFailed,

  /// The editor did not start, or ended with an error.
  editorFailed,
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

/// A line that says what went wrong, for a few seconds.
final class ScreenshotPreviewNoticed extends ScreenshotPreviewState {
  const ScreenshotPreviewNoticed(this.notice, {required this.until});

  final PreviewNotice notice;
  final Duration until;

  /// How long the line stays: as long as Undo.
  static const Duration time = ScreenshotPreviewDeleted.undoTime;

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
  /// A new capture replaces whatever the card showed. A screenshot's
  /// thumbnail flies in from what was captured; a recording's card slides
  /// in.
  static ScreenshotPreviewState captured(
    ScreenshotCapture capture,
    Duration now,
  ) => ScreenshotPreviewShown(
    capture,
    ScreenshotPreviewTimer.start(now, length: capture.shownFor),
    entry: switch (capture.kind) {
      CaptureKind.screenshot => ScreenshotPreviewEntry.captured,
      CaptureKind.recording => ScreenshotPreviewEntry.slid,
    },
  );

  /// Something went wrong: the line takes the card's place, unless the
  /// editor is open on a capture, whose result the card still waits for.
  static ScreenshotPreviewState noticed(
    ScreenshotPreviewState state,
    PreviewNotice notice,
    Duration now,
  ) => state is ScreenshotPreviewEditing && !state.handingOff
      ? state
      : ScreenshotPreviewNoticed(
          notice,
          until: now + ScreenshotPreviewNoticed.time,
        );

  /// The check found private details in the card's capture: the card
  /// grows in place and stays [ScreenshotPreviewTimer.withFinds]. A card
  /// for another capture, or one already grown, stays as it is.
  static ScreenshotPreviewState found(
    ScreenshotPreviewState state,
    int serial,
    PrivateDetails details,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewShown(:final capture, :final timer, :final entry)
        when capture.serial == serial && capture.privateDetails == null =>
      ScreenshotPreviewShown(
        capture.withDetails(details, clipboardItemId: capture.clipboardItemId),
        timer.restart(now, ScreenshotPreviewTimer.withFinds),
        entry: entry,
      ),
    _ => state,
  };

  /// Hide or its Undo changed the card's capture to [changed] (the same
  /// serial): its time starts again, so Undo stays in reach.
  static ScreenshotPreviewState changed(
    ScreenshotPreviewState state,
    ScreenshotCapture changed,
    Duration now,
  ) => switch (state) {
    ScreenshotPreviewShown(:final capture, :final timer, :final entry)
        when capture.serial == changed.serial =>
      ScreenshotPreviewShown(
        changed,
        timer.restart(now, changed.shownFor),
        entry: entry,
      ),
    _ => state,
  };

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
    ScreenshotPreviewDeleted(:final until) ||
    ScreenshotPreviewNoticed(
      :final until,
    ) when now >= until => const ScreenshotPreviewHidden(),
    _ => state,
  };

  /// Swiped off screen; the file stays.
  static ScreenshotPreviewState swiped(ScreenshotPreviewState state) =>
      switch (state) {
        ScreenshotPreviewShown() ||
        ScreenshotPreviewDeleted() ||
        ScreenshotPreviewNoticed() => const ScreenshotPreviewHidden(),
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
      ScreenshotPreviewTimer.start(now, length: capture.shownFor),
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
      ScreenshotPreviewTimer.start(now, length: result.shownFor),
      entry: ScreenshotPreviewEntry.edited,
    );
  }

  /// A screenshot is about to be taken, or a recording to start: the card
  /// leaves the screen at once, and a deleted capture stays deleted.
  static ScreenshotPreviewState cleared(ScreenshotPreviewState state) =>
      switch (state) {
        ScreenshotPreviewShown() ||
        ScreenshotPreviewLeaving() ||
        ScreenshotPreviewDeleted() ||
        ScreenshotPreviewNoticed() => const ScreenshotPreviewHidden(),
        ScreenshotPreviewEditing() => handedOff(state),
        _ => state,
      };
}

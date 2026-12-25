import 'dart:io';

import 'screenshot_preview_state.dart';

/// What Delete does to a capture's file, and how Undo brings it back.
/// Each call throws a [FileSystemException] when it cannot do its work.
abstract interface class CaptureRemoval {
  /// Takes the file away at once.
  Future<void> remove(ScreenshotCapture capture);

  /// Brings the file back as it was.
  Future<void> restore(ScreenshotCapture capture);

  /// Undo's time is over: the file stays gone.
  Future<void> forget(ScreenshotCapture capture);
}

/// A screenshot: the file is deleted, and the bytes the card holds for its
/// thumbnail are written back.
final class RewrittenRemoval implements CaptureRemoval {
  const RewrittenRemoval();

  @override
  Future<void> remove(ScreenshotCapture capture) async {
    await File(capture.path).delete();
  }

  @override
  Future<void> restore(ScreenshotCapture capture) async {
    await File(capture.path).writeAsBytes(capture.bytes, flush: true);
  }

  @override
  Future<void> forget(ScreenshotCapture capture) async {}
}

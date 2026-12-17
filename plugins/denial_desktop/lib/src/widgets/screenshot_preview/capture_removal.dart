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

/// A recording, too large to hold in memory: the file is renamed to a
/// hidden name beside itself, renamed back by Undo, and deleted once
/// Undo's time is over.
final class SetAsideRemoval implements CaptureRemoval {
  const SetAsideRemoval();

  /// Where [path] waits while Undo can still bring it back: hidden, and
  /// without a video's extension, so no gallery lists it.
  static String asideOf(String path) {
    final slash = path.lastIndexOf('/');
    return '${path.substring(0, slash + 1)}'
        '.${path.substring(slash + 1)}.deleted';
  }

  @override
  Future<void> remove(ScreenshotCapture capture) async {
    await File(capture.path).rename(asideOf(capture.path));
  }

  @override
  Future<void> restore(ScreenshotCapture capture) async {
    await File(asideOf(capture.path)).rename(capture.path);
  }

  @override
  Future<void> forget(ScreenshotCapture capture) async {
    final aside = File(asideOf(capture.path));
    if (await aside.exists()) await aside.delete();
  }
}

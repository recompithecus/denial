import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'screen_recorder_command.dart';

/// A recording on disk, with what the preview card shows of it.
class ScreenRecordingFile {
  const ScreenRecordingFile({
    required this.path,
    this.length,
    this.pixelSize,
    this.firstFrame,
  });

  /// Absolute path of the MP4.
  final String path;

  /// How long it plays, when ffmpeg could say.
  final Duration? length;
  final Size? pixelSize;

  /// Its first frame as a PNG no larger than
  /// [ScreenRecorder.thumbnailLongSide], when ffmpeg could read one.
  final Uint8List? firstFrame;
}

/// Reads the recording at [path]: null when no video is there (a recorder
/// that failed, or one stopped before the screen showed anything). Without
/// a working ffmpeg the file is still a recording, with nothing known
/// about it.
///
/// This takes any MP4, so a recording the plain `screen-record` made, or
/// one the editor saved, reads the same way.
Future<ScreenRecordingFile?> readScreenRecording(
  String path, {
  required Map<String, String> environment,
  String encoder = ScreenRecorder.encoder,
  Duration patience = const Duration(seconds: 10),
}) async {
  try {
    if (await File(path).length() == 0) return null;
  } on FileSystemException {
    return null;
  }
  final image = File(
    '${await _scratch(environment)}/recording-$pid-${_serial++}.png',
  );
  try {
    final arguments = screenRecordingFrameArguments(
      file: path,
      image: image.path,
    );
    final result = await Process.run(
      encoder,
      arguments.sublist(1),
      environment: environment,
      includeParentEnvironment: false,
      stdoutEncoding: null,
    ).timeout(patience);
    final facts = readRecordingFacts(result.stderr as String);
    Uint8List? firstFrame;
    if (result.exitCode == 0 && await image.exists()) {
      firstFrame = await image.readAsBytes();
    }
    return ScreenRecordingFile(
      path: path,
      length: facts.length,
      pixelSize: facts.pixelSize,
      firstFrame: firstFrame,
    );
  } on Object {
    // No ffmpeg, or one that hangs on this file.
    return ScreenRecordingFile(path: path);
  } finally {
    try {
      await image.delete();
    } on FileSystemException {
      // Never written.
    }
  }
}

int _serial = 0;

Future<String> _scratch(Map<String, String> environment) async {
  final runtime = environment['XDG_RUNTIME_DIR'];
  final base = runtime == null || runtime.isEmpty
      ? Directory.systemTemp.path
      : runtime;
  final directory = await Directory('$base/denial').create(recursive: true);
  return directory.path;
}

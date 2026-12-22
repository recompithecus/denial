/// What the shell asks of the optional `screen-record` program (Phonewave's
/// services/screen/screen-record) and of the `ffmpeg` it encodes with.
///
/// `screen-record capture [--size N] [--fps N] -- <ffmpeg output arguments>`
/// captures the first output into ffmpeg; everything here is pure, so the
/// arguments, the names and what is read back are tested without either
/// program.
library;

import 'dart:ui' show Size;

abstract final class ScreenRecorder {
  /// The capture program on `PATH`.
  static const String program = 'screen-record';

  /// The encoder `screen-record` runs, and the shell runs to read a
  /// recording's first frame and length.
  static const String encoder = 'ffmpeg';

  /// Under the videos directory, as `screen-record` itself uses.
  static const String folder = 'Screen recordings';

  static const int framesPerSecond = 60;

  /// PulseAudio's name for the monitor of the default sink: the system's
  /// sound, never the microphone. PipeWire answers to it through
  /// pipewire-pulse.
  static const String systemSound = '@DEFAULT_MONITOR@';

  /// The longer side of the first frame the card shows, in pixels.
  static const int thumbnailLongSide = 480;

  /// `$XDG_RUNTIME_DIR/<stateName>` holds the recording process's ID and
  /// the file it writes, on two lines, while it records: `screen-record`'s
  /// own contract, which a recording the shell starts keeps too.
  static const String stateName = 'screen-record';

  /// `<stateName>.exit` holds the exit status of a recording the shell
  /// started, once it has ended.
  static const String exitName = 'screen-record.exit';
}

/// Where recordings go: `$XDG_VIDEOS_DIR/Screen recordings`, else
/// `~/Videos/Screen recordings`. Null without a home.
String? screenRecordingsDirectory(Map<String, String> environment) {
  final videos = environment['XDG_VIDEOS_DIR'];
  if (videos != null && videos.startsWith('/')) {
    return '${_trimmed(videos)}/${ScreenRecorder.folder}';
  }
  final home = environment['HOME'];
  if (home == null || !home.startsWith('/')) return null;
  return '${_trimmed(home)}/Videos/${ScreenRecorder.folder}';
}

String _trimmed(String directory) =>
    directory.length > 1 && directory.endsWith('/')
    ? directory.substring(0, directory.length - 1)
    : directory;

/// `Recording-YYYYMMDD-HHMMSS.mp4` for a recording started at [local].
String screenRecordingName(DateTime local) {
  String two(int value) => value.toString().padLeft(2, '0');
  final date =
      '${local.year.toString().padLeft(4, '0')}'
      '${two(local.month)}${two(local.day)}';
  final time = '${two(local.hour)}${two(local.minute)}${two(local.second)}';
  return 'Recording-$date-$time.mp4';
}

/// The command that records into [file] until it gets SIGINT.
///
/// [shorterSide] is the output's shorter side in pixels, so the recording
/// keeps the output's own size. [sound] is a PulseAudio source, or null for
/// a recording without sound.
///
/// - H.264 from x264 at its fastest preset, a key frame each second (what a
///   trim without encoding can cut at), 4:2:0 as every player takes.
/// - AAC from [sound]; `-shortest` ends the file with the picture, and its
///   buffer stays short, or ffmpeg keeps seconds of raw frames in memory.
/// - `hybrid_fragmented`: the file is written in fragments, playable up to
///   the last one if the recorder is killed, and becomes an ordinary MP4
///   when the recording ends properly.
/// - `-n`: never over a file that is already there.
List<String> screenRecorderArguments({
  required String program,
  required int shorterSide,
  required String file,
  String? sound,
}) => [
  program,
  'capture',
  '--size',
  '$shorterSide',
  '--fps',
  '${ScreenRecorder.framesPerSecond}',
  '--',
  if (sound != null) ...['-f', 'pulse', '-i', sound],
  '-map',
  '0:v',
  if (sound != null) ...[
    '-map',
    '1:a',
    '-c:a',
    'aac',
    '-b:a',
    '160k',
    '-shortest',
    '-shortest_buf_duration',
    '0.5',
  ],
  '-c:v',
  'libx264',
  '-preset',
  'ultrafast',
  '-crf',
  '20',
  '-g',
  '${ScreenRecorder.framesPerSecond}',
  '-pix_fmt',
  'yuv420p',
  '-threads',
  '2',
  '-movflags',
  '+hybrid_fragmented',
  '-n',
  file,
];

/// [arguments] inside a `/bin/sh` wrapper for deniald's application
/// launcher, which reports neither the process nor its exit. While the
/// recorder runs, [statePath] holds its process ID and [file]; once it has
/// ended, [exitPath] holds its exit status and [statePath] is gone.
List<String> screenRecorderLaunch({
  required List<String> arguments,
  required String statePath,
  required String exitPath,
  required String file,
}) => [
  '/bin/sh',
  '-c',
  _wrapper,
  'denial-screen-record',
  statePath,
  exitPath,
  file,
  ...arguments,
];

const String _wrapper = r'''state=$1
exit=$2
file=$3
shift 3
rm -f "$exit"
"$@" &
child=$!
printf '%s\n%s\n' "$child" "$file" > "$state.new" && mv -f "$state.new" "$state"
wait "$child"
status=$?
printf '%s\n' "$status" > "$exit.new" && mv -f "$exit.new" "$exit"
rm -f "$state"''';

/// The process and the file a state file names, or null when it names
/// none, such as one cut short.
({int pid, String path})? readScreenRecordState(String contents) {
  final lines = contents.split('\n');
  if (lines.length < 2) return null;
  final pid = int.tryParse(lines[0].trim());
  final path = lines[1];
  if (pid == null || pid <= 0 || !path.startsWith('/')) return null;
  return (pid: pid, path: path);
}

/// The command that writes a recording's first frame to [image], no larger
/// than [ScreenRecorder.thumbnailLongSide]; its standard error also says
/// the recording's length and size ([readRecordingFacts]).
List<String> screenRecordingFrameArguments({
  required String file,
  required String image,
}) {
  const side = ScreenRecorder.thumbnailLongSide;
  return [
    ScreenRecorder.encoder,
    '-hide_banner',
    '-nostdin',
    '-i',
    file,
    '-frames:v',
    '1',
    '-update',
    '1',
    '-vf',
    'scale=w=$side:h=$side:force_original_aspect_ratio=decrease',
    '-y',
    image,
  ];
}

/// A recording's length and picture size as ffmpeg prints them for its
/// input (`Duration: 00:00:08.00, …` and `Video: h264 …, 1216x2688 …`), or
/// null where it printed none.
({Duration? length, Size? pixelSize}) readRecordingFacts(String output) {
  Duration? length;
  final duration = RegExp(r'Duration: (\d+):(\d\d):(\d\d)(?:\.(\d+))?')
      .firstMatch(output);
  if (duration != null) {
    final fraction = duration.group(4) ?? '';
    final milliseconds = fraction.isEmpty
        ? 0
        : int.parse(fraction.padRight(3, '0').substring(0, 3));
    length = Duration(
      hours: int.parse(duration.group(1)!),
      minutes: int.parse(duration.group(2)!),
      seconds: int.parse(duration.group(3)!),
      milliseconds: milliseconds,
    );
  }
  Size? pixelSize;
  // The first video stream of the input; the output's own lines follow.
  final video = RegExp(
    r'Stream #0:\d+.*: Video: .*?[, ](\d{2,5})x(\d{2,5})[, \n]',
  ).firstMatch(output);
  if (video != null) {
    pixelSize = Size(
      double.parse(video.group(1)!),
      double.parse(video.group(2)!),
    );
  }
  return (length: length, pixelSize: pixelSize);
}

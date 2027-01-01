import 'dart:ui' show Rect;

/// The screenshot editor's command line, as agreed with denial-apps:
/// `denial-markup [--share] [--fresh] [--scale S] [--from X,Y,W,H] PATH`.
/// On Done with a saved result it prints `saved <absolute path>`, then
/// optionally `redacted`, and exits 0; closing without saving prints
/// nothing.
abstract final class MarkupEditor {
  static const String program = 'denial-markup';

  /// Where denial-apps installs it when it is not on PATH.
  static const String installed = '/usr/lib/denial-apps/denial-markup';

  static const CaptureEditor editor = CaptureEditor(
    program: program,
    installed: installed,
    resultName: 'markup',
  );
}

/// An editor the preview card opens a capture in.
class CaptureEditor {
  const CaptureEditor({
    required this.program,
    required this.installed,
    required this.resultName,
  });

  /// Its name on PATH.
  final String program;

  /// Where denial-apps installs it when it is not on PATH.
  final String installed;

  /// What its result files are called: `<resultName>-<pid>-<n>.result`.
  final String resultName;

  /// The editor to run: [program] in [path] (the session's PATH), else
  /// [installed]; null when neither exists, and the card then offers only
  /// Delete.
  String? resolve(String? path, bool Function(String candidate) isExecutable) {
    for (final directory in (path ?? '').split(':')) {
      if (!directory.startsWith('/')) continue;
      final candidate = directory.endsWith('/')
          ? '$directory$program'
          : '$directory/$program';
      if (isExecutable(candidate)) return candidate;
    }
    return isExecutable(installed) ? installed : null;
  }
}

/// [MarkupEditor.editor], resolved.
String? resolveMarkupEditor(
  String? path,
  bool Function(String candidate) isExecutable,
) => MarkupEditor.editor.resolve(path, isExecutable);

/// The editor's arguments for [file].
List<String> markupArguments({
  required String file,
  required bool share,
  required bool fresh,
  required double scale,
  required Rect from,
}) {
  const number = captureArgumentNumber;
  return [
    if (share) '--share',
    if (fresh) '--fresh',
    if (scale.isFinite && scale > 0) ...['--scale', number(scale)],
    if ([
      from.left,
      from.top,
      from.width,
      from.height,
    ].every((v) => v.isFinite)) ...[
      '--from',
      [from.left, from.top, from.width, from.height].map(number).join(','),
    ],
    file,
  ];
}

/// [value] as an editor's argument: two decimals at most, none when whole.
String captureArgumentNumber(double value) {
  final rounded = (value * 100).round() / 100;
  return rounded == rounded.truncateToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
}

/// How the editor ended.
sealed class MarkupResult {
  const MarkupResult();
}

/// Done with a saved result at [path]; [redacted] when it hid something.
final class MarkupSaved extends MarkupResult {
  const MarkupSaved(this.path, {required this.redacted});

  final String path;
  final bool redacted;
}

/// Closed without saving.
final class MarkupClosed extends MarkupResult {
  const MarkupClosed();
}

/// Ended with [exitCode] other than 0, or said something the shell cannot
/// read; the card stays gone.
final class MarkupFailed extends MarkupResult {
  const MarkupFailed(this.exitCode);

  final int? exitCode;
}

/// Reads the editor's [exitCode] and standard output.
MarkupResult parseMarkupResult(int? exitCode, String stdout) {
  if (exitCode != 0) return MarkupFailed(exitCode);
  final lines = stdout
      .split('\n')
      .map((line) => line.trimRight())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);
  if (lines.isEmpty) return const MarkupClosed();
  const prefix = 'saved ';
  final first = lines.first;
  if (!first.startsWith(prefix)) return const MarkupFailed(0);
  final path = first.substring(prefix.length);
  if (!path.startsWith('/')) return const MarkupFailed(0);
  return MarkupSaved(
    path,
    redacted: lines.length > 1 && lines[1] == 'redacted',
  );
}

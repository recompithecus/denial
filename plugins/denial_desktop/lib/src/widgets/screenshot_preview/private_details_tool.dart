import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import 'markup_editor.dart' show CaptureEditor;
import 'markup_launch.dart' show readMarkupResultFile;
import 'private_details.dart';

/// `denial-redact`, the tool that finds private details in an image, hides
/// them and puts them back (nutus `apps/redact`).
abstract final class DenialRedact {
  static const CaptureEditor tool = CaptureEditor(
    program: 'denial-redact',
    installed: '/usr/lib/denial-apps/denial-redact',
    resultName: 'redact',
  );

  /// The automatic read has a 1-s deadline on the NPU; the rest is the
  /// launcher, the tool's start and the preview's write.
  static const Duration checkTime = Duration(seconds: 4);
  static const Duration hideTime = Duration(seconds: 10);

  static String _number(double value) {
    final safe = value.isFinite && value > 0 ? value : 1.0;
    final rounded = (safe * 100).round() / 100;
    return rounded == rounded.truncateToDouble()
        ? rounded.toInt().toString()
        : rounded.toString();
  }

  static List<String> checkArguments(
    String path, {
    required double scale,
    required String preview,
  }) => [
    'check',
    path,
    '--json',
    '--context',
    'screenshot',
    '--preview',
    preview,
    '--scale',
    _number(scale),
  ];

  /// The check's own object comes on stdin (`--boxes -`): no second read.
  static List<String> hideArguments(String path, {required double scale}) => [
    'hide',
    path,
    '--json',
    '--keep-original',
    '--scale',
    _number(scale),
    '--boxes',
    '-',
  ];

  static List<String> restoreArguments(String path) => [
    'restore',
    path,
    '--json',
  ];

  /// Whether a `hide` or `restore` answer says it did its work.
  static bool did(String stdout, String status) {
    try {
      final decoded = jsonDecode(stdout.trim());
      return decoded is Map<String, Object?> && decoded['status'] == status;
    } on FormatException {
      return false;
    }
  }
}

/// What the card asks of the tool. Every call answers null or false when the
/// tool fails, is missing or takes too long; the card then stays as it is.
abstract interface class PrivateDetailsTool {
  /// The finds in [path], writing the hidden preview to [preview].
  Future<PrivateDetailsCheck?> check(
    String path, {
    required double scale,
    required String preview,
  });

  /// Hides [check]'s boxes in [path], in place; the tool keeps the original.
  Future<bool> hide(
    String path, {
    required PrivateDetailsCheck check,
    required double scale,
  });

  /// Puts the kept original back over [path].
  Future<bool> restore(String path);
}

/// Runs one command line and returns its exit status and standard output.
typedef CommandRun = Future<({int exitCode, String stdout})?> Function(
  List<String> arguments, {
  String? stdin,
  required Duration timeout,
});

/// [PrivateDetailsTool] over `denial-redact` at [program].
final class DenialRedactTool implements PrivateDetailsTool {
  const DenialRedactTool(this.program, this.run);

  final String program;
  final CommandRun run;

  @override
  Future<PrivateDetailsCheck?> check(
    String path, {
    required double scale,
    required String preview,
  }) async {
    final ended = await run([
      program,
      ...DenialRedact.checkArguments(path, scale: scale, preview: preview),
    ], timeout: DenialRedact.checkTime);
    if (ended == null || ended.exitCode != 0) return null;
    return PrivateDetailsCheck.parse(ended.stdout);
  }

  @override
  Future<bool> hide(
    String path, {
    required PrivateDetailsCheck check,
    required double scale,
  }) async {
    final ended = await run(
      [program, ...DenialRedact.hideArguments(path, scale: scale)],
      stdin: check.json,
      timeout: DenialRedact.hideTime,
    );
    return ended != null &&
        ended.exitCode == 0 &&
        DenialRedact.did(ended.stdout, 'hidden');
  }

  @override
  Future<bool> restore(String path) async {
    final ended = await run([
      program,
      ...DenialRedact.restoreArguments(path),
    ], timeout: DenialRedact.hideTime);
    return ended != null &&
        ended.exitCode == 0 &&
        DenialRedact.did(ended.stdout, 'restored');
  }
}

/// A command run through deniald's application launcher, as the editor is
/// (`markup_launch.dart`): the launcher reports neither the exit nor the
/// output, so an `sh` wrapper writes both to a result file, which this
/// polls. [launch] is the launcher; [directory] holds the result files.
final class LaunchedCommand {
  LaunchedCommand({
    required this.launch,
    required this.directory,
    this.poll = const Duration(milliseconds: 40),
  });

  final bool Function(List<String> argv) launch;
  final String directory;
  final Duration poll;
  int _serial = 0;

  /// The wrapper: result path, stdin path ([noInput] for none), the
  /// command; it deletes a stdin file once the command has run.
  static const String wrapper = r'''out=$1
in=$2
shift 2
"$@" < "$in" > "$out.part"
status=$?
[ "$in" = /dev/null ] || rm -f "$in"
printf '\nexit %s\n' "$status" >> "$out.part"
mv -f "$out.part" "$out"''';

  /// What the wrapper reads as stdin when the command takes none. The
  /// launcher refuses an empty argument (SystemCommandArguments), so "no
  /// input" is a path too.
  static const String noInput = '/dev/null';

  /// The launcher's argv for [arguments], with its result at [result].
  static List<String> argv(
    List<String> arguments, {
    required String result,
    String input = noInput,
  }) => [
    '/bin/sh',
    '-c',
    wrapper,
    'denial-redact-result',
    result,
    input,
    ...arguments,
  ];

  Future<({int exitCode, String stdout})?> call(
    List<String> arguments, {
    String? stdin,
    required Duration timeout,
  }) async {
    final name = '${DenialRedact.tool.resultName}-$pid-${++_serial}';
    final result = File('$directory/$name.result');
    final input = stdin == null ? null : File('$directory/$name.in');
    try {
      await Directory(directory).create(recursive: true);
      await input?.writeAsString(stdin!, flush: true);
    } on FileSystemException {
      return null;
    }
    if (!launch(
      argv(arguments, result: result.path, input: input?.path ?? noInput),
    )) {
      // Refused (SystemCommandArguments) or no launcher: say so, as a
      // silent refusal looks like a check that found nothing.
      debugPrint('private details: the launcher refused ${arguments.first}');
      await _delete(input);
      return null;
    }
    final until = DateTime.now().add(timeout);
    while (!await result.exists()) {
      if (DateTime.now().isAfter(until)) {
        // Too late for the card; the file stays for nobody, so remove it
        // once it comes.
        unawaited(_deleteWhenWritten(result, timeout));
        return null;
      }
      await Future<void>.delayed(poll);
    }
    try {
      final contents = await result.readAsString();
      await result.delete();
      return readMarkupResultFile(contents);
    } on FileSystemException {
      return null;
    }
  }

  static Future<void> _delete(File? file) async {
    try {
      await file?.delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  static Future<void> _deleteWhenWritten(File result, Duration wait) async {
    final until = DateTime.now().add(wait * 3);
    while (DateTime.now().isBefore(until)) {
      if (await result.exists()) return _delete(result);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }
}

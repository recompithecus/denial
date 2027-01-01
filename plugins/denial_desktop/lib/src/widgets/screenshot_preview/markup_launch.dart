/// The editor runs through deniald's own application launcher, so it gets
/// the session environment, the activation token and a process of its own
/// like any app. The launcher reports neither the exit nor the output, so
/// a small `sh` wrapper keeps both in [resultPath]: the editor's standard
/// output, then a last line `exit N`, renamed into place when the editor
/// has ended. The editor's own contract is unchanged.
List<String> markupLaunchArguments({
  required String editor,
  required List<String> arguments,
  required String resultPath,
}) => [
  '/bin/sh',
  '-c',
  _wrapper,
  'denial-markup-result',
  resultPath,
  editor,
  ...arguments,
];

const String _wrapper = r'''out=$1
shift
"$@" > "$out.part"
status=$?
printf '\nexit %s\n' "$status" >> "$out.part"
mv -f "$out.part" "$out"''';

/// The exit status and standard output in a result file the wrapper wrote,
/// or null when the file has no exit line, such as one cut short.
({int exitCode, String stdout})? readMarkupResultFile(String contents) {
  final trimmed = contents.trimRight();
  final newline = trimmed.lastIndexOf('\n');
  final last = trimmed.substring(newline + 1);
  const prefix = 'exit ';
  if (!last.startsWith(prefix)) return null;
  final exitCode = int.tryParse(last.substring(prefix.length));
  if (exitCode == null) return null;
  return (
    exitCode: exitCode,
    stdout: newline < 0 ? '' : trimmed.substring(0, newline),
  );
}

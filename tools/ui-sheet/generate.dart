// Builds the UI sheet: `dart tools/ui-sheet/generate.dart IN OUT`.
// IN holds the exports (shell-tokens.json, app-tokens.json, renders/,
// stills/, provenance.json, fonts/); OUT gets a static site.
import 'dart:io';

import 'lib/data.dart';
import 'lib/page.dart';

void _copyDir(String from, String to) {
  final source = Directory(from);
  if (!source.existsSync()) return;
  for (final entry in source.listSync(recursive: true)) {
    if (entry is! File) continue;
    final rel = entry.path.substring(from.length);
    File('$to$rel')
      ..createSync(recursive: true)
      ..writeAsBytesSync(entry.readAsBytesSync());
  }
}

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: dart tools/ui-sheet/generate.dart IN OUT');
    exit(2);
  }
  final [input, output] = args;
  final toolDir = File.fromUri(Platform.script).parent.path;
  final data = SheetData(input);
  if (data.ids.isEmpty) {
    stderr.writeln('$input/shell-tokens.json has no themes');
    exit(1);
  }
  Directory(output).createSync(recursive: true);
  File('$output/index.html').writeAsStringSync(page(data, toolDir));
  File('$output/tokens.html').writeAsStringSync(tokensPage(data));
  for (final asset in [
    'sheet.css',
    'rules.css',
    'tokens.css',
    'sheet.js',
    'tokens.js',
  ]) {
    File('$toolDir/assets/$asset').copySync('$output/$asset');
  }
  File('$toolDir/../../assets/branding/denial-mark.svg')
      .copySync('$output/denial-mark.svg');
  _copyDir('$input/renders', '$output/renders');
  _copyDir('$input/stills', '$output/stills');
  _copyDir('$input/site-fonts', '$output/fonts');
  for (final json in [
    'shell-tokens.json',
    'app-tokens.json',
    'provenance.json',
  ]) {
    final file = File('$input/$json');
    if (file.existsSync()) file.copySync('$output/$json');
  }
  stdout.writeln('wrote $output/index.html (${data.ids.join(', ')})');
}

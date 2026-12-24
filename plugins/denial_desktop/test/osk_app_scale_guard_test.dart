// Guards the keyboard's sheet height: every call that sizes it through
// ReferenceShellMetrics passes the sheet's whole shape, `stripOverHalves`
// (layout C) and `appScale` (App size), so the sheet, the insets apps get,
// the touch regions and every overlay that rides on the keyboard see the
// same height. A call without them sizes a different keyboard.
import 'dart:io';

import 'package:test/test.dart';

/// The metrics that take the sheet's shape.
final _call = RegExp(
  r'ReferenceShellMetrics\.(edgePanelHeight|edgePanelRect|'
  r'edgePanelScrollStripRect|softwareKeyboardRegions|systemOverlayRect)\(',
);

/// The text of the call starting at [start]: up to its closing parenthesis.
String _arguments(String source, int start) {
  var depth = 0;
  for (var i = start; i < source.length; i++) {
    final c = source[i];
    if (c == '(') depth++;
    if (c == ')' && --depth == 0) return source.substring(start, i + 1);
  }
  return source.substring(start);
}

void main() {
  test('every keyboard-sizing call passes stripOverHalves and appScale', () {
    final missing = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => !file.path.endsWith('reference_shell_metrics.dart'));
    for (final file in files) {
      final source = file.readAsStringSync();
      for (final match in _call.allMatches(source)) {
        final args = _arguments(source, match.end - 1);
        for (final name in ['stripOverHalves', 'appScale']) {
          if (!args.contains('$name:')) {
            final line =
                '\n'.allMatches(source.substring(0, match.start)).length + 1;
            missing.add('${file.path}:$line lacks $name');
          }
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason: 'pass the sheet\'s shape: oskStripOverHalvesProvider, oskAppScaleProvider',
    );
  });
}

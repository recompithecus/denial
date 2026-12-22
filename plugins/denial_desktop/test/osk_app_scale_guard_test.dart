// Guards App size on the keyboard: every place that sizes the keyboard's
// sheet through ReferenceShellMetrics passes `appScale` beside
// `stripOverHalves`, so the sheet, the insets apps get and the touch
// regions all see the same height. A new call without it would leave one
// of them at App size 1.
import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('every keyboard-sizing call passes appScale', () {
    final missing = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => !file.path.contains('/widgets/osk/'));
    final argument = RegExp(r'^\s*stripOverHalves:');
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!argument.hasMatch(lines[i])) continue;
        final window = lines.skip(i).take(5).join('\n');
        if (!window.contains('appScale')) {
          missing.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(missing, isEmpty, reason: 'pass appScale: oskAppScaleProvider');
  });
}

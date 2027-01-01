import 'package:denial_desktop/src/state/recents_stats_action.dart';
import 'package:test/test.dart';

void main() {
  const tasks = 'org.denialwm.Tasks.desktop';
  const monitor = 'org.example.Monitor.desktop';
  String? target(Object? value) =>
      recentsStatsTarget(value, [monitor, tasks], (id) => id);

  test('default resolves Tasks only when installed', () {
    expect(target(null), tasks);
    expect(recentsStatsTarget(null, [monitor], (id) => id), isNull);
  });

  test('custom ids match only the configured desktop entry', () {
    expect(target('org.example.Monitor'), monitor);
    expect(target(monitor), monitor);
    for (final action in ['none', '', false, 'org.example.Missing']) {
      expect(target(action), isNull);
    }
  });
}

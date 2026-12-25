import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A home with a user and a system applications folder.
({DesktopAppsRepository repository, String user, String system}) _env() {
  final root = Directory.systemTemp.createTempSync('denial-hidden-apps-');
  addTearDown(() => root.deleteSync(recursive: true));
  final home = p.join(root.path, 'home');
  final dataHome = p.join(home, '.local', 'share');
  final system = p.join(root.path, 'usr', 'share');
  final paths = RuntimePaths(
    environment: {
      'HOME': home,
      'XDG_DATA_HOME': dataHome,
      'XDG_DATA_DIRS': system,
      'XDG_CURRENT_DESKTOP': 'Denial',
    },
  );
  return (
    repository: DesktopAppsRepository(paths: paths),
    user: p.join(dataHome, 'applications'),
    system: p.join(system, 'applications'),
  );
}

void _write(String dir, String id, String body) {
  final file = File(p.join(dir, id))..parent.createSync(recursive: true);
  file.writeAsStringSync('[Desktop Entry]\nType=Application\n$body');
}

void main() {
  test('an app Denial hid is listed only among the hidden apps', () async {
    final env = _env();
    _write(env.system, 'welcome.desktop', 'Name=Welcome\nExec=welcome\n');
    // Hide app writes the user's own entry of the same ID.
    _write(
      env.user,
      'welcome.desktop',
      'NoDisplay=true\nX-Denial-Hidden=true\nName=Welcome\nExec=welcome\n',
    );
    _write(env.system, 'files.desktop', 'Name=Files\nExec=files\n');

    final shown = await env.repository.loadApplications();
    final hidden = await env.repository.loadHiddenApplications();

    expect(shown.map((app) => app.id), contains('files.desktop'));
    expect(shown.map((app) => app.id), isNot(contains('welcome.desktop')));
    expect(hidden.map((app) => app.id), ['welcome.desktop']);
    expect(hidden.single.name, 'Welcome');
  });

  test('an entry hidden from the start is not a hidden app', () async {
    final env = _env();
    _write(env.system, 'portal.desktop', 'NoDisplay=true\nName=P\nExec=p\n');

    expect(await env.repository.loadHiddenApplications(), isEmpty);
  });
}

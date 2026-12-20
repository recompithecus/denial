import 'dart:io';

import 'package:denial_flutter_sdk/src/launcher/models/desktop_app.dart';
import 'package:denial_flutter_sdk/src/launcher/models/desktop_app_details.dart';
import 'package:denial_flutter_sdk/src/launcher/repositories/desktop_apps_repository.dart';
import 'package:denial_flutter_sdk/src/launcher/runtime_paths.dart';
import 'package:denial_flutter_sdk/src/launcher/services/desktop_app_visibility.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _firefox = '''
[Desktop Entry]
Type=Application
Name=Firefox
Exec=firefox --name firefox %U
Icon=firefox
Actions=new-private-window;new-window;profile-manager-window;missing;

[Desktop Action new-private-window]
Exec=firefox --private-window %U
Name=New Private Window
Name[de]=Neues privates Fenster

[Desktop Action new-window]
Exec=firefox --new-window %U
Name=New Window

[Desktop Action profile-manager-window]
Name=Profile Manager

[Desktop Action unlisted]
Exec=firefox --unlisted
Name=Unlisted
''';

void main() {
  late Directory root;
  late RuntimePaths paths;
  late String user;
  late String system;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('denial-app-menu-');
    user = p.join(root.path, 'data', 'applications');
    system = p.join(root.path, 'system', 'applications');
    await Directory(user).create(recursive: true);
    await Directory(system).create(recursive: true);
    paths = RuntimePaths(
      environment: {
        'HOME': root.path,
        'XDG_DATA_HOME': p.join(root.path, 'data'),
        'XDG_DATA_DIRS': p.join(root.path, 'system'),
        'LANG': 'de_DE.UTF-8',
        'PATH': '',
      },
    );
  });

  tearDown(() => root.delete(recursive: true));

  Future<DesktopApp> install(String dir, String id, String text) async {
    await File(p.join(dir, id)).writeAsString(text);
    final repository = DesktopAppsRepository(paths: paths);
    return (await repository.loadApplications()).singleWhere(
      (app) => app.id == id,
    );
  }

  group('desktop actions', () {
    test(
      'follow the Actions key, localized, and need a name and a command',
      () async {
        final app = await install(system, 'firefox.desktop', _firefox);
        final details = await DesktopAppsRepository(paths: paths)
            .loadDetails(app);
        expect(details.actions.map((action) => action.id), [
          'new-private-window',
          'new-window',
        ]);
        expect(details.actions.first.name, 'Neues privates Fenster');
        expect(details.actions.first.exec, 'firefox --private-window %U');
        expect(details.installer, isNull);
      },
    );

    test('an unreadable entry has no details', () async {
      final app = await install(system, 'firefox.desktop', _firefox);
      await File(app.desktopPath).delete();
      final details = await DesktopAppsRepository(paths: paths)
          .loadDetails(app);
      expect(details.actions, isEmpty);
      expect(details.installer, isNull);
    });
  });

  group('installers', () {
    test('Droidloom exports name their package and Android user', () async {
      final app = await install(user, 'droidloom-1.desktop', '''
[Desktop Entry]
Type=Application
Name=OBDLink
Exec=droidloomctl launch obd %u
X-Droidloom-Package=OCTech.Mobile.Applications.OBDLink
X-Droidloom-User=10
''');
      final installer = (await DesktopAppsRepository(
        paths: paths,
      ).loadDetails(app)).installer;
      expect(installer, isA<DroidloomInstaller>());
      installer as DroidloomInstaller;
      expect(installer.package, 'OCTech.Mobile.Applications.OBDLink');
      expect(installer.androidUser, 10);
    });

    test('Flatpak exports are system-wide unless under the user', () async {
      final exports = p.join(
        root.path,
        '.local',
        'share',
        'flatpak',
        'exports',
        'share',
        'applications',
      );
      await Directory(exports).create(recursive: true);
      final app = await install(exports, 'org.signal.Signal.desktop', '''
[Desktop Entry]
Type=Application
Name=Signal
Exec=flatpak run org.signal.Signal
X-Flatpak=org.signal.Signal
''');
      final installer = (await DesktopAppsRepository(
        paths: paths,
      ).loadDetails(app)).installer;
      expect(installer, isA<FlatpakInstaller>());
      installer as FlatpakInstaller;
      expect(installer.appId, 'org.signal.Signal');
      expect(installer.systemWide, isFalse);
    });
  });

  group('hiding', () {
    test(
      'a user entry with NoDisplay hides a system app; Undo removes it',
      () async {
        final app = await install(system, 'firefox.desktop', _firefox);
        final visibility = DesktopAppVisibility(paths: paths);
        final hiding = await visibility.hide(app);

        expect(hiding.path, p.join(user, 'firefox.desktop'));
        final written = await File(hiding.path).readAsString();
        expect(written, contains('[Desktop Entry]\nNoDisplay=true\n'));
        expect(written, contains('[Desktop Action new-window]'));
        expect(await File(app.desktopPath).readAsString(), _firefox);
        final repository = DesktopAppsRepository(paths: paths);
        expect(await repository.loadApplications(), isEmpty);

        await visibility.undo(hiding);
        expect(await File(hiding.path).exists(), isFalse);
        expect(
          (await repository.loadApplications()).single.desktopPath,
          app.desktopPath,
        );
      },
    );

    test("the app's own user entry is hidden in place and restored", () async {
      const own =
          '[Desktop Entry]\nType=Application\nName=OBD\n'
          'Exec=obd\nNoDisplay=false\n';
      final app = await install(user, 'droidloom-1.desktop', own);
      final visibility = DesktopAppVisibility(paths: paths);
      final hiding = await visibility.hide(app);

      final written = await File(app.desktopPath).readAsString();
      expect('NoDisplay='.allMatches(written), hasLength(1));
      expect(written, contains('NoDisplay=true'));
      expect(written, contains('${DesktopAppVisibility.hiddenKey}=true'));

      await visibility.undo(hiding);
      expect(await File(app.desktopPath).readAsString(), own);
    });

    test('a linked user entry is linked again on Undo', () async {
      final target = p.join(root.path, 'firefox.desktop');
      await File(target).writeAsString(_firefox);
      await Link(p.join(user, 'firefox.desktop')).create(target);
      final app = (await DesktopAppsRepository(
        paths: paths,
      ).loadApplications()).single;
      final visibility = DesktopAppVisibility(paths: paths);
      final hiding = await visibility.hide(app);
      expect(await FileSystemEntity.isLink(hiding.path), isFalse);
      expect(await File(target).readAsString(), _firefox);

      await visibility.undo(hiding);
      expect(await Link(hiding.path).target(), target);
    });

    test('only the [Desktop Entry] group changes', () {
      final hidden = DesktopAppVisibility.hiddenEntry(
        '[Desktop Entry]\nName=A\nNoDisplay=false\n\n'
        '[Desktop Action x]\nNoDisplay=false\n',
      );
      expect(
        hidden,
        '[Desktop Entry]\nNoDisplay=true\n'
        '${DesktopAppVisibility.hiddenKey}=true\nName=A\n\n'
        '[Desktop Action x]\nNoDisplay=false\n',
      );
      expect(
        () => DesktopAppVisibility.hiddenEntry('Name=A\n'),
        throwsFormatException,
      );
    });
  });
}

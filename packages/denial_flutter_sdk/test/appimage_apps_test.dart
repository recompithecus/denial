import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:denial_flutter_sdk/src/launcher/models/desktop_app.dart';
import 'package:denial_flutter_sdk/src/launcher/models/desktop_app_details.dart';
import 'package:denial_flutter_sdk/src/launcher/repositories/desktop_apps_repository.dart';
import 'package:denial_flutter_sdk/src/launcher/runtime_paths.dart';
import 'package:denial_flutter_sdk/src/launcher/services/app_uninstaller.dart';
import 'package:denial_flutter_sdk/src/launcher/services/desktop_app_details_reader.dart';
import 'package:denial_flutter_sdk/src/launcher/services/appimage_removal.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A type 2 AppImage runtime's ELF header and sections, with [update] in
/// `.upd_info` as the runtime reserves it (1024 bytes, zero-padded).
Uint8List appImageBytes({String update = '', int type = 2}) {
  const names = '\u0000.shstrtab\u0000.upd_info\u0000';
  const headers = 64, entry = 64, count = 3;
  const namesAt = headers + entry * count;
  final namesAtEnd = namesAt + names.length;
  final bytes = ByteData(namesAtEnd + 1024 + 16);
  final out = bytes.buffer.asUint8List();
  out.setAll(0, [0x7f, 0x45, 0x4c, 0x46, 2, 1, 1, 0, 0x41, 0x49, type]);
  bytes
    ..setUint64(0x28, headers, Endian.little)
    ..setUint16(0x3a, entry, Endian.little)
    ..setUint16(0x3c, count, Endian.little)
    ..setUint16(0x3e, 1, Endian.little);
  void section(int index, int name, int offset, int size) {
    final at = headers + index * entry;
    bytes
      ..setUint32(at, name, Endian.little)
      ..setUint64(at + 0x18, offset, Endian.little)
      ..setUint64(at + 0x20, size, Endian.little);
  }

  section(1, 1, namesAt, names.length);
  section(2, 11, namesAtEnd, 1024);
  out.setAll(namesAt, ascii.encode(names));
  out.setAll(namesAtEnd, utf8.encode(update));
  return out;
}

void main() {
  late Directory root;
  late RuntimePaths paths;
  late String data;
  late String applications;
  late String appImages;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('denial-appimage-');
    data = p.join(root.path, 'data');
    applications = p.join(data, 'applications');
    appImages = p.join(root.path, 'Applications');
    await Directory(applications).create(recursive: true);
    await Directory(appImages).create(recursive: true);
    paths = RuntimePaths(
      environment: {
        'HOME': root.path,
        'XDG_DATA_HOME': data,
        'XDG_DATA_DIRS': p.join(root.path, 'system'),
        'PATH': '',
      },
    );
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> appImage(String name, {String update = ''}) async {
    final path = p.join(appImages, name);
    await File(path).writeAsBytes(appImageBytes(update: update));
    return path;
  }

  Future<DesktopApp> entry(String id, String exec, {String? icon}) async {
    await File(p.join(applications, id)).writeAsString(
      '[Desktop Entry]\nType=Application\nName=Craft\nExec=$exec\n'
      '${icon == null ? '' : 'Icon=$icon\n'}',
    );
    return (await DesktopAppsRepository(
      paths: paths,
    ).loadApplications()).singleWhere((app) => app.id == id);
  }

  Future<DesktopAppInstaller?> installerOf(DesktopApp app) async =>
      (await DesktopAppDetailsReader(paths: paths).load(app)).installer;

  group('detection', () {
    test('an entry that runs an AppImage in the home has it as installer, '
        'with its update information', () async {
      final path = await appImage(
        'figcraft-0.21.0-linux-aarch64.AppImage',
        update: 'gh-releases-zsync|storytold|figcraft|latest|f.zsync',
      );
      final app = await entry(
        'ai.storyteller.figcraft.desktop',
        '"$path" %U',
        icon: 'ai.storyteller.figcraft',
      );
      final installer = await installerOf(app);
      expect(installer, isA<AppImageInstaller>());
      installer as AppImageInstaller;
      expect(installer.path, path);
      expect(installer.desktopPath, app.desktopPath);
      expect(installer.icon, 'ai.storyteller.figcraft');
      expect(
        installer.updateInformation,
        'gh-releases-zsync|storytold|figcraft|latest|f.zsync',
      );
    });

    test('appimage-run counts, and empty update information is none', () async {
      final path = await appImage('Tool.AppImage');
      final app = await entry('tool.desktop', 'appimage-run $path %f');
      final installer = await installerOf(app) as AppImageInstaller;
      expect(installer.path, path);
      expect(installer.updateInformation, isNull);
    });

    test(
      'the website its entry names is kept; other schemes are not',
      () async {
        final path = await appImage('Site.AppImage');
        for (final (line, homepage) in [
          (
            'X-AppImage-Homepage=https://example.org/app',
            'https://example.org/app',
          ),
          ('URL=file:///etc/passwd', null),
        ]) {
          await File(p.join(applications, 'site.desktop')).writeAsString(
            '[Desktop Entry]\nType=Application\nName=Site\nExec=$path\n$line\n',
          );
          final app = (await DesktopAppsRepository(
            paths: paths,
          ).loadApplications()).single;
          final installer = await installerOf(app) as AppImageInstaller;
          expect(installer.homepage, homepage);
        }
      },
    );

    test('a script named .AppImage is no AppImage', () async {
      final path = p.join(appImages, 'Beeper-fixed.AppImage');
      await File(path).writeAsString('#!/usr/bin/env bash\nexec true\n');
      expect(await installerOf(await entry('b.desktop', path)), isNull);
    });

    test('an AppImage outside the home, behind a link, read-only, or with '
        'a system entry has none', () async {
      final elsewhere = await Directory.systemTemp.createTemp('denial-other-');
      addTearDown(() => elsewhere.delete(recursive: true));
      final outside = p.join(elsewhere.path, 'Out.AppImage');
      await File(outside).writeAsBytes(appImageBytes());
      expect(await installerOf(await entry('out.desktop', outside)), isNull);

      final real = await appImage('Real.AppImage');
      final link = p.join(appImages, 'Link.AppImage');
      await Link(link).create(real);
      expect(await installerOf(await entry('link.desktop', link)), isNull);

      final locked = await appImage('Locked.AppImage');
      await Process.run('chmod', ['a-w', locked]);
      expect(await installerOf(await entry('locked.desktop', locked)), isNull);

      final system = p.join(root.path, 'system', 'applications');
      await Directory(system).create(recursive: true);
      await File(p.join(system, 'sys.desktop')).writeAsString(
        '[Desktop Entry]\nType=Application\nName=Sys\nExec=$real\n',
      );
      final app = (await DesktopAppsRepository(
        paths: paths,
      ).loadApplications()).singleWhere((app) => app.id == 'sys.desktop');
      expect(await installerOf(app), isNull);
    });
  });

  group('removal', () {
    test('trashes the AppImage, deletes the entry and its own icons', () async {
      final path = await appImage('Craft.AppImage');
      final app = await entry(
        'craft.desktop',
        '"$path" %F',
        icon: 'ai.storyteller.craft',
      );
      final icons = [
        p.join(data, 'icons', 'ai.storyteller.craft.png'),
        p.join(
          data,
          'icons',
          'hicolor',
          '64x64',
          'apps',
          'ai.storyteller.craft.png',
        ),
        p.join(
          data,
          'icons',
          'hicolor',
          'scalable',
          'apps',
          'ai.storyteller.craft.svg',
        ),
      ];
      final unrelated = p.join(
        data,
        'icons',
        'hicolor',
        '64x64',
        'apps',
        'x.png',
      );
      for (final icon in [...icons, unrelated]) {
        await File(icon).create(recursive: true);
      }
      final installer = await installerOf(app) as AppImageInstaller;

      final failure = await AppUninstaller(paths: paths).uninstall(installer);

      expect(failure, isNull);
      expect(await File(path).exists(), isFalse);
      expect(await File(app.desktopPath).exists(), isFalse);
      for (final icon in icons) {
        expect(await File(icon).exists(), isFalse, reason: icon);
      }
      expect(await File(unrelated).exists(), isTrue);
      final trashed = File(p.join(data, 'Trash', 'files', 'Craft.AppImage'));
      expect(await trashed.readAsBytes(), appImageBytes());
      final info = await File(
        p.join(data, 'Trash', 'info', 'Craft.AppImage.trashinfo'),
      ).readAsString();
      expect(info, startsWith('[Trash Info]\nPath=${Uri.file(path).path}\n'));
      expect(
        info,
        matches(RegExp(r'DeletionDate=\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\n$')),
      );
    });

    test('an icon path in the data directory goes; one another entry uses '
        'stays', () async {
      final own = p.join(data, 'icons', 'beeper.png');
      await File(own).create(recursive: true);
      final path = await appImage('Beeper.AppImage');
      final app = await entry('beeper.desktop', path, icon: own);
      await AppUninstaller(paths: paths)
          .uninstall(await installerOf(app) as AppImageInstaller);
      expect(await File(own).exists(), isFalse);

      final shared = p.join(data, 'icons', 'shared.png');
      await File(shared).create(recursive: true);
      final second = await appImage('Second.AppImage');
      final secondApp = await entry('second.desktop', second, icon: 'shared');
      await entry('other.desktop', 'other', icon: 'shared');
      await AppUninstaller(paths: paths)
          .uninstall(await installerOf(secondApp) as AppImageInstaller);
      expect(await File(shared).exists(), isTrue);
      expect(await File(second).exists(), isFalse);
    });

    test('a name already in the trash takes the next free one', () async {
      final removal = AppImageRemoval(
        paths: paths,
        clock: () => DateTime(2026, 12, 19, 8, 5, 3),
      );
      for (var copy = 0; copy < 2; copy += 1) {
        final path = await appImage('Craft.AppImage');
        expect(await removal.trash(path), isNull);
      }
      final files = p.join(data, 'Trash', 'files');
      expect(await File(p.join(files, 'Craft.AppImage')).exists(), isTrue);
      expect(await File(p.join(files, 'Craft.2.AppImage')).exists(), isTrue);
      expect(
        await File(p.join(data, 'Trash', 'info', 'Craft.2.AppImage.trashinfo'))
            .readAsString(),
        endsWith('DeletionDate=2026-12-19T08:05:03\n'),
      );
    });

    test('paths are written as file URIs encode them', () {
      expect(
        AppImageRemoval.trashInfo('/home/s/My Apps/Ä.AppImage', DateTime(2026)),
        '[Trash Info]\nPath=/home/s/My%20Apps/%C3%84.AppImage\n'
        'DeletionDate=2026-01-01T00:00:00\n',
      );
    });

    test('an AppImage that cannot move stays, and so does its entry', () async {
      final path = await appImage('Craft.AppImage');
      final app = await entry('craft.desktop', path);
      final installer = await installerOf(app) as AppImageInstaller;
      // A file where the trash should be.
      await File(p.join(data, 'Trash')).writeAsString('');
      final failure = await AppUninstaller(paths: paths).uninstall(installer);
      expect(failure, isNotNull);
      expect(await File(path).exists(), isTrue);
      expect(await File(app.desktopPath).exists(), isTrue);
    });
  });
}

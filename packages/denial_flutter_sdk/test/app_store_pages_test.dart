import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/src/launcher/models/desktop_app_details.dart';
import 'package:denial_flutter_sdk/src/launcher/services/app_store_pages.dart';
import 'package:denial_flutter_sdk/src/launcher/services/droidloom_control.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('denial-store-pages-');
  });

  tearDown(() => root.delete(recursive: true));

  /// A program that prints [output] for the arguments it is asked with,
  /// and fails for any others.
  Future<String> program(String name, Map<String, String> output) async {
    final path = p.join(root.path, name);
    final cases = output.entries
        .map((entry) => '  "${entry.key}") echo "${entry.value}" ;;')
        .join('\n');
    await File(
      path,
    ).writeAsString('#!/bin/sh\ncase "\$*" in\n$cases\n  *) exit 1 ;;\nesac\n');
    await Process.run('chmod', ['+x', path]);
    return path;
  }

  /// A droidloomd that describes every package with [application].
  Future<DroidloomControl> droidloom(Map<String, Object?>? application) async {
    final path = p.join(root.path, 'control.sock');
    final server = await ServerSocket.bind(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    );
    addTearDown(server.close);
    server.listen((client) async {
      await utf8.decoder.bind(client).join();
      client.write(
        jsonEncode(
          application == null
              ? {'ok': false, 'message': 'cell is stopped'}
              : {'ok': true, 'message': 'read', 'application': application},
        ),
      );
      await client.close();
    });
    return DroidloomControl(socket: path);
  }

  group('Flatpak', () {
    const signal = FlatpakInstaller('org.signal.Signal', systemWide: true);

    test('a software centre opens its appstream page', () async {
      final pages = AppStorePages(
        xdgMime: await program('xdg-mime', {
          'query default x-scheme-handler/appstream':
              'org.gnome.Software.desktop',
        }),
        flatpak: await program('flatpak', {}),
      );
      expect(
        await pages.find(signal),
        const StoreLink('appstream://org.signal.Signal'),
      );
    });

    test(
      'without one, Flathub apps open on Flathub; others have none',
      () async {
        final pages = AppStorePages(
          xdgMime: await program('xdg-mime', {
            'query default x-scheme-handler/appstream': '',
          }),
          flatpak: await program('flatpak', {
            'info --show-origin --system org.signal.Signal': 'flathub',
            'info --show-origin --user io.github.x.Rellure': 'rellure-origin',
          }),
        );
        expect(
          await pages.find(signal),
          const StoreLink('https://flathub.org/apps/org.signal.Signal'),
        );
        expect(
          await pages.find(
            const FlatpakInstaller('io.github.x.Rellure', systemWide: false),
          ),
          isNull,
        );
      },
    );

    test('missing programs mean no page', () async {
      final pages = AppStorePages(
        xdgMime: p.join(root.path, 'none'),
        flatpak: p.join(root.path, 'none'),
      );
      expect(await pages.find(signal), isNull);
    });
  });

  group('Android', () {
    const chatgpt = DroidloomInstaller('com.openai.chatgpt');

    Future<String> market() => program('xdg-mime', {
      'query default x-scheme-handler/market': 'droidloom-play.desktop',
    });

    test('an app goes to the host handler of market links while Droidloom '
        'names no installer', () async {
      final pages = AppStorePages(
        droidloom: await droidloom({'system': false}),
        xdgMime: await market(),
      );
      expect(
        await pages.find(chatgpt),
        const StoreLink('market://details?id=com.openai.chatgpt'),
      );
    });

    test(
      'a named store opens the page itself; another installer none',
      () async {
        final store = AppStorePages(
          droidloom: await droidloom({
            'system': false,
            'installer': 'com.aurora.store',
          }),
          xdgMime: await market(),
        );
        final page = await store.find(
          const DroidloomInstaller('com.openai.chatgpt', androidUser: 10),
        );
        expect(page, isA<AndroidStoreLink>());
        page as AndroidStoreLink;
        expect(page.store, 'com.aurora.store');
        expect(page.androidUser, 10);
        expect(page.uri, 'market://details?id=com.openai.chatgpt');
      },
    );

    test('the package installer and no installer give no page', () async {
      for (final installer in ['com.google.android.packageinstaller', null]) {
        final pages = AppStorePages(
          droidloom: await droidloom({'system': false, 'installer': installer}),
          xdgMime: await market(),
        );
        expect(await pages.find(chatgpt), isNull, reason: '$installer');
        await File(p.join(root.path, 'control.sock')).delete();
      }
    });

    test(
      'system apps, a stopped Android and no market handler give none',
      () async {
        expect(
          await AppStorePages(
            droidloom: await droidloom({'system': true}),
            xdgMime: await market(),
          ).find(chatgpt),
          isNull,
        );
        await File(p.join(root.path, 'control.sock')).delete();
        expect(
          await AppStorePages(
            droidloom: await droidloom(null),
            xdgMime: await market(),
          ).find(chatgpt),
          isNull,
        );
        await File(p.join(root.path, 'control.sock')).delete();
        expect(
          await AppStorePages(
            droidloom: await droidloom({'system': false}),
            xdgMime: await program('xdg-mime', {}),
          ).find(chatgpt),
          isNull,
        );
      },
    );
  });

  group('AppImage', () {
    AppImageInstaller appImage({String? homepage, String? update}) =>
        AppImageInstaller(
          '/home/s/Applications/x.AppImage',
          desktopPath: '/home/s/.local/share/applications/x.desktop',
          homepage: homepage,
          updateInformation: update,
        );

    test('its homepage comes first, then its GitHub releases', () async {
      const pages = AppStorePages();
      expect(
        await pages.find(
          appImage(
            homepage: 'https://example.org',
            update: 'gh-releases-zsync|a|b|latest|b.zsync',
          ),
        ),
        const WebsiteLink('https://example.org'),
      );
      expect(
        await pages.find(
          appImage(update: 'gh-releases-zsync|storytold|figcraft|latest|f'),
        ),
        const WebsiteLink('https://github.com/storytold/figcraft/releases'),
      );
    });

    test('other update kinds and odd names give none', () {
      expect(appImageWebsite(appImage()), isNull);
      expect(
        appImageWebsite(appImage(update: 'zsync|https://x/y.zsync')),
        isNull,
      );
      expect(
        appImageWebsite(appImage(update: 'gh-releases-zsync|a/../b|c|l|f')),
        isNull,
      );
    });
  });

  test('apps without an installer have no page', () async {
    expect(await const AppStorePages().find(null), isNull);
  });
}

// The launcher's app menu: what Denial's own menu lacks. Each extra row does
// its action, Undo brings a hidden app back, and a row with nothing to do
// for the app is not there.
import 'dart:io';

import 'package:denial_desktop/src/desktop/desktop_app_menu.dart';
import 'package:denial_desktop/src/desktop/desktop_app_menu_extras.dart';
import 'package:denial_desktop/src/launcher/widgets/app_undo_bar.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _entry = '[Desktop Entry]\nType=Application\nName=Craft\nExec=craft\n';
const _flatpak = FlatpakInstaller('org.craft.Craft', systemWide: false);

class _Reader implements DesktopAppDetailsReader {
  const _Reader(this.details);
  final DesktopAppDetails details;
  @override
  Future<DesktopAppDetails> load(DesktopApp app) async => details;
}

class _Pages extends AppStorePages {
  const _Pages(this.page);
  final AppStorePage? page;
  @override
  Future<AppStorePage?> find(DesktopAppInstaller? installer) async => page;
}

class _Uninstaller implements AppUninstaller {
  final removed = <DesktopAppInstaller>[];
  @override
  Future<String?> uninstall(DesktopAppInstaller installer) async {
    removed.add(installer);
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bridge extends DenialBridge {
  final launched = <List<String>>[];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Launcher extends AppLauncher {
  _Launcher() : super(bridge: _Bridge());
  final pages = <AppStorePage>[];
  @override
  bool openStorePage(AppStorePage page) {
    pages.add(page);
    return true;
  }
}

/// Home, which has the app at the first cell.
class _Home extends HomeGridController {
  _Home(this.app);
  final DesktopApp app;
  final restored = <HomePlace>[];
  var refreshes = 0;

  @override
  Future<HomeGridState> build() async =>
      HomeGridState(slots: [HomeGridItem.app(app)]);
  @override
  HomePlace? placeOf(String id) =>
      (id: id, cells: const {HomeOrientation.portrait: 0});
  @override
  void restoreToHome(HomePlace place) => restored.add(place);
  @override
  Future<void> refreshDesktopApps({String reason = 'manual'}) async =>
      refreshes += 1;
}

class _Desk {
  _Desk(this.tester, this.folder, this.app, this.home);
  final WidgetTester tester;
  final Directory folder;
  final DesktopApp app;
  final _Home home;
  final launcher = _Launcher();
  final uninstaller = _Uninstaller();
  var left = 0;
  final info = <DesktopApp>[];

  /// The user's own entry, which hides the app.
  File get own => File('${folder.path}/data/applications/${app.id}');

  bool shows(String label) => find.text(label).evaluate().isNotEmpty;

  /// Clicks a row; its files are written outside the test's clock.
  Future<void> click(String label) async {
    await tester.runAsync(() async {
      await tester.tap(find.text(label));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump(const Duration(milliseconds: 20));
      }
    });
  }
}

Future<_Desk> _open(
  WidgetTester tester, {
  DesktopAppInstaller? installer,
  AppStorePage? page,
}) async {
  final folder = Directory.systemTemp.createTempSync('app-menu');
  addTearDown(() => folder.deleteSync(recursive: true));
  final system = File('${folder.path}/system/craft.desktop')
    ..createSync(recursive: true)
    ..writeAsStringSync(_entry);
  final app = DesktopApp(
    id: 'craft.desktop',
    name: 'Craft',
    exec: 'craft',
    desktopPath: system.path,
    categories: const [],
    actions: const [
      DesktopAppAction(id: 'new', name: 'New World', exec: 'craft --new'),
    ],
  );
  final desk = _Desk(tester, folder, app, _Home(app));
  final menu = GlobalKey<DesktopAppMenuState>();
  late DesktopAppMenuExtras extras;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        runtimePathsProvider.overrideWithValue(
          RuntimePaths(
            environment: {
              'HOME': folder.path,
              'XDG_DATA_HOME': '${folder.path}/data',
            },
          ),
        ),
        desktopAppDetailsReaderProvider.overrideWithValue(
          _Reader(DesktopAppDetails(installer: installer)),
        ),
        appStorePagesProvider.overrideWithValue(_Pages(page)),
        appUninstallerProvider.overrideWithValue(desk.uninstaller),
        appLauncherProvider.overrideWithValue(desk.launcher),
        homeGridControllerProvider.overrideWith(() => desk.home),
      ],
      child: MaterialApp(
        // The ink's shader is an asset, which this run has none of.
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShellTheme(
          data: const ShellThemeData(),
          child: Consumer(
            builder: (context, ref, _) {
              ref.watch(homeGridControllerProvider);
              extras = DesktopAppMenuExtras(ref, onLeave: () => desk.left += 1);
              return Stack(
                children: [
                  Positioned.fill(
                    child: DesktopAppMenu(
                      key: menu,
                      onLaunchAction: (_, _) {},
                      onOpenAppInfo: desk.info.add,
                      onClosed: () {},
                      extraRows: extras.rows,
                    ),
                  ),
                  Positioned.fill(
                    child: AppUndoBar(
                      undo: ref.watch(desktopAppMenuUndoProvider),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  expect(await extras.load(app), isTrue);
  final opened = menu.currentState!.open(app, const Offset(40, 40));
  await tester.pumpAndSettle();
  await opened;
  await tester.pumpAndSettle();
  return desk;
}

/// Takes the menu away. In a debug build its overlay says that an entry was
/// not removed first (ShellOverlayHost).
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  expect(
    '${tester.takeException() ?? '_overlay == null'}',
    contains('_overlay == null'),
  );
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  testWidgets("the extra rows follow Denial's own", (tester) async {
    final desk = await _open(
      tester,
      installer: _flatpak,
      page: const StoreLink('https://flathub.org/apps/org.craft.Craft'),
    );
    final labels = [
      'New World',
      'App info',
      'Open in store',
      'Hide app',
      'Uninstall',
    ];
    final tops = [
      for (final label in labels) tester.getTopLeft(find.text(label)).dy,
    ];
    expect(tops, [...tops]..sort());
    // The same row as Denial's own: size, place and style.
    final own = tester.getRect(
      find.ancestor(
        of: find.text('App info'),
        matching: find.byType(MenuItemButton),
      ),
    );
    for (final label in labels.skip(2)) {
      final row = tester.getRect(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(MenuItemButton),
        ),
      );
      expect((row.left, row.size), (own.left, own.size), reason: label);
    }
    await desk.click('App info');
    expect(desk.info, [desk.app]);
    await _end(tester);
  });

  testWidgets('an app with nothing to open or remove has no row for it', (
    tester,
  ) async {
    final desk = await _open(tester);
    expect(desk.shows('Hide app'), isTrue);
    expect(desk.shows('Open in store'), isFalse);
    expect(desk.shows('Open website'), isFalse);
    expect(desk.shows('Uninstall'), isFalse);
    await _end(tester);
  });

  for (final (label, page) in const [
    ('Open in store', StoreLink('https://flathub.org/apps/org.craft.Craft')),
    ('Open website', WebsiteLink('https://craft.example')),
  ]) {
    testWidgets('$label opens it and closes the launcher', (tester) async {
      final desk = await _open(tester, page: page);
      await desk.click(label);
      expect(desk.launcher.pages, [page]);
      expect(desk.left, 1);
      await _end(tester);
    });
  }

  testWidgets('Hide app hides it, and Undo restores it and its place', (
    tester,
  ) async {
    final desk = await _open(tester);
    await desk.click('Hide app');
    expect(desk.own.readAsStringSync(), contains('NoDisplay=true'));
    expect(desk.left, 0, reason: 'the launcher stays, for Undo');
    expect(desk.shows('Undo'), isTrue);

    await desk.click('Undo');
    expect(desk.own.existsSync(), isFalse);
    expect(desk.home.restored.map((place) => place.id), [
      HomeGridItem.app(desk.app).id,
    ]);
    expect(desk.home.refreshes, 2);
    await _end(tester);
  });

  testWidgets('Uninstall asks for a second click', (tester) async {
    final desk = await _open(tester, installer: _flatpak);
    await desk.click('Uninstall');
    expect(desk.uninstaller.removed, isEmpty);
    expect(desk.shows('Uninstall'), isFalse, reason: 'it asks now');
    await desk.click('Click again to uninstall');
    expect(desk.uninstaller.removed, [_flatpak]);
    // What is uninstalled cannot come back.
    expect(desk.shows('Undo'), isFalse);
    await _end(tester);
  });
}

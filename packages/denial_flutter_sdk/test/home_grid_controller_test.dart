import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// A home directory with desktop entries for [apps] and, when given, a
/// saved home layout.
class _Home {
  _Home(this.dir);

  final Directory dir;

  RuntimePaths get paths => RuntimePaths(
    environment: {
      'HOME': dir.path,
      'XDG_DATA_DIRS': p.join(dir.path, 'system'),
    },
  );

  File get layout =>
      File(p.join(dir.path, '.config', 'denia-home', 'layout.json'));

  Future<void> install(List<String> apps) async {
    final applications = Directory(p.join(dir.path, 'system', 'applications'));
    await applications.create(recursive: true);
    for (final id in apps) {
      await File(p.join(applications.path, '$id.desktop')).writeAsString(
        '[Desktop Entry]\nType=Application\nName=$id\nExec=$id\n',
      );
    }
  }

  Future<void> save(Map<String, Object?> layout) async {
    await this.layout.parent.create(recursive: true);
    await this.layout.writeAsString(jsonEncode(layout));
  }

  /// A fresh start of home: a new container reads the files again.
  Future<(ProviderContainer, HomeGridState)> start() async {
    final container = ProviderContainer(
      overrides: [runtimePathsProvider.overrideWithValue(paths)],
    );
    addTearDown(container.dispose);
    final state = await container.read(homeGridControllerProvider.future);
    return (container, state);
  }
}

Future<_Home> _home() async {
  final dir = await Directory.systemTemp.createTemp('home-grid');
  addTearDown(() => dir.delete(recursive: true));
  return _Home(dir);
}

List<String?> _ids(HomeGridState state) => [
  for (final item in state.slots) item?.id,
];

Future<Map<String, Object?>> _saved(_Home home) async {
  // Saving is not awaited by the controller; give it a moment.
  for (var i = 0; i < 50; i += 1) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (await home.layout.exists()) {
      final text = await home.layout.readAsString();
      if (text.endsWith('\n')) {
        return jsonDecode(text) as Map<String, Object?>;
      }
    }
  }
  throw StateError('layout.json was not written');
}

void main() {
  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  test('a first start puts the clock and every app on home', () async {
    final home = await _home();
    await home.install(['a', 'b']);
    final (_, state) = await home.start();
    expect(_ids(state), [
      'widget:clock',
      null,
      'app:a.desktop',
      'app:b.desktop',
    ]);
    expect(state.apps.map((app) => app.id), ['app:a.desktop', 'app:b.desktop']);
    final saved = await _saved(home);
    expect(saved['version'], 6);
    expect(saved['seen'], ['app:a.desktop', 'app:b.desktop']);
  });

  test('an upgraded layout keeps every id in its cell', () async {
    final home = await _home();
    await home.install(['a', 'b', 'c']);
    final portrait = [
      {'id': 'widget:clock', 'colSpan': 2, 'rowSpan': 1},
      null,
      'app:c.desktop',
      {
        'id': 'folder:x',
        'name': 'Tools',
        'apps': ['app:a.desktop', 'app:b.desktop'],
      },
    ];
    await home.save({'version': 5, 'portrait': portrait, 'drawer': true});
    final (_, state) = await home.start();
    expect(_ids(state), ['widget:clock', null, 'app:c.desktop', 'folder:x']);
    final saved = await _saved(home);
    expect(saved['portrait'], portrait);
    expect(saved['seen'], ['app:a.desktop', 'app:b.desktop', 'app:c.desktop']);
    expect(saved['addNewApps'], isTrue);
  });

  test('an empty home survives a restart and an orientation change, while '
      'the drawer lists every app', () async {
    final home = await _home();
    await home.install(['a', 'b']);
    await home.save({
      'version': 6,
      'portrait': <Object?>[],
      'landscape': ['app:a.desktop', 'widget:clock'],
      'drawer': true,
      'addNewApps': false,
      'seen': ['app:a.desktop', 'app:b.desktop'],
    });
    final (container, state) = await home.start();
    expect(state.slots, isEmpty);
    expect(state.apps.map((app) => app.id), ['app:a.desktop', 'app:b.desktop']);
    final controller = container.read(homeGridControllerProvider.notifier);
    controller.arrange(HomeOrientation.portrait, 16);
    controller.arrange(HomeOrientation.landscape, 24);
    expect(container.read(homeGridControllerProvider).value!.slots, isEmpty);
    await home.install(['c']);
    await controller.refreshDesktopApps();
    final refreshed = container.read(homeGridControllerProvider).value!;
    expect(refreshed.slots, isEmpty);
    expect(refreshed.apps.map((app) => app.id), contains('app:c.desktop'));
    await _saved(home);
    final (_, again) = await home.start();
    expect(again.slots, isEmpty);
  });

  group('every app stays reachable', () {
    Future<(HomeGridController, ProviderContainer)> drawerOff(
      _Home home,
    ) async {
      await home.install(['a', 'b']);
      await home.save({
        'version': 6,
        'portrait': ['app:a.desktop', 'app:b.desktop'],
        'drawer': false,
        'seen': ['app:a.desktop', 'app:b.desktop'],
      });
      final (container, _) = await home.start();
      return (container.read(homeGridControllerProvider.notifier), container);
    }

    HomeGridState read(ProviderContainer container) =>
        container.read(homeGridControllerProvider).value!;

    test('removing an app with the drawer off turns the drawer on, and '
        'undo turns it off again', () async {
      final (controller, container) = await drawerOff(await _home());
      final removal = controller.removeFromHome('app:b.desktop')!;
      expect(removal.drawerTurnedOn, isTrue);
      expect(read(container).drawer, isTrue);
      expect(_ids(read(container)), ['app:a.desktop', null]);
      controller.undoRemoval(removal, 16);
      expect(read(container).drawer, isFalse);
      expect(_ids(read(container)), ['app:a.desktop', 'app:b.desktop']);
    });

    test('keeping new apps off home turns the drawer on', () async {
      final (controller, container) = await drawerOff(await _home());
      expect(controller.setAddNewApps(false), isTrue);
      expect(read(container).drawer, isTrue);
    });

    test('the drawer turns off only once every app is on home', () async {
      final (controller, container) = await drawerOff(await _home());
      controller.removeFromHome('app:a.desktop');
      expect(controller.setDrawer(false), HomeDrawerChange.needsPutBack);
      expect(read(container).drawer, isTrue);
      expect(controller.setDrawer(false, putBack: true), HomeDrawerChange.done);
      expect(read(container).drawer, isFalse);
      expect(read(container).appsOffHome, isEmpty);
      expect(read(container).everyAppReachable, isTrue);
    });

    test('a hand-edited file cannot hide an app', () async {
      final home = await _home();
      await home.install(['a', 'b']);
      await home.save({
        'version': 6,
        'portrait': ['app:a.desktop'],
        'drawer': false,
        'addNewApps': false,
        'seen': ['app:a.desktop', 'app:b.desktop'],
      });
      final (_, state) = await home.start();
      expect(_ids(state), ['app:a.desktop']);
      expect(state.drawer, isTrue);
    });
  });
}

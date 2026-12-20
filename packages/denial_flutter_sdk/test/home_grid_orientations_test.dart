import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_fixture.dart';

const _portrait = [
  'app:camera.desktop',
  'app:files.desktop',
  'app:c.desktop',
  'app:d.desktop',
];

/// As on Simon's phone: in landscape, Files sits in a folder and Camera in a
/// cell of its own.
const _landscape = [
  null,
  null,
  {
    'id': 'folder:x',
    'name': 'Folder',
    'apps': ['app:c.desktop', 'app:files.desktop'],
  },
  'app:d.desktop',
  null,
  'app:camera.desktop',
];

/// Home with both orientations saved, shown in portrait.
Future<(TestHome, HomeGridController, ProviderContainer)> _phone() async {
  final home = await testHome();
  await home.install(['camera', 'files', 'c', 'd', 'e']);
  await home.save({
    'version': 6,
    'portrait': _portrait,
    'landscape': _landscape,
    'drawer': true,
    'addNewApps': false,
    'seen': [
      for (final id in ['camera', 'files', 'c', 'd', 'e']) 'app:$id.desktop',
    ],
  });
  final (container, _) = await home.start();
  final controller = container.read(homeGridControllerProvider.notifier);
  controller.arrange(HomeOrientation.portrait, 16);
  return (home, controller, container);
}

HomeGridState _read(ProviderContainer container) =>
    container.read(homeGridControllerProvider).value!;

bool Function(Map<String, Object?>) _has(String key, Object? layout) =>
    (saved) => equals(layout).matches(saved[key], {});

void main() {
  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  test(
    'undo puts an app back in both orientations, each in its own place',
    () async {
      final (home, controller, _) = await _phone();
      final files = controller.removeFromHome('app:files.desktop')!;
      final camera = controller.removeFromHome('app:camera.desktop')!;
      final removed = await savedWhen(
        home,
        (saved) => (saved['landscape']! as List)[5] == null,
      );
      expect(removed['landscape'], [
        null,
        null,
        {
          'id': 'folder:x',
          'name': 'Folder',
          'apps': ['app:c.desktop'],
        },
        'app:d.desktop',
        null,
        null,
      ]);
      controller.undoRemoval(camera, 16);
      controller.undoRemoval(files, 16);
      final back = await savedWhen(home, _has('landscape', _landscape));
      expect(back['landscape'], _landscape);
      expect(back['portrait'], _portrait);
    },
  );

  test('undo after turning the phone goes where the shown orientation had '
      'it', () async {
    final (home, controller, container) = await _phone();
    controller.arrange(HomeOrientation.landscape, 24);
    final camera = controller.removeFromHome('app:camera.desktop')!;
    expect(camera.index, 5);
    controller.arrange(HomeOrientation.portrait, 16);
    controller.undoRemoval(camera, 16);
    expect(slotIds(_read(container)), _portrait);
    final back = await savedWhen(home, _has('landscape', _landscape));
    expect(back['landscape'], _landscape);
  });

  test('a folder taken off in landscape comes back whole, and portrait gets '
      'its apps back in their cells', () async {
    final (home, controller, _) = await _phone();
    controller.arrange(HomeOrientation.landscape, 24);
    final folder = controller.removeFromHome('folder:x')!;
    final removed = await savedWhen(
      home,
      (saved) => (saved['portrait']! as List)[1] == null,
    );
    expect(removed['portrait'], [
      'app:camera.desktop',
      null,
      null,
      'app:d.desktop',
    ]);
    controller.undoRemoval(folder, 24);
    final back = await savedWhen(home, _has('portrait', _portrait));
    expect(back['portrait'], _portrait);
    expect(back['landscape'], _landscape);
  });

  test('add to home puts an app where the other orientation had it, and one '
      'it never had in its first free cell', () async {
    final (home, controller, container) = await _phone();
    controller.removeFromHome('app:camera.desktop');
    expect(controller.addToHome('app:camera.desktop', 16), isTrue);
    expect(controller.addToHome('app:e.desktop', 16), isTrue);
    expect(slotIds(_read(container)), [..._portrait, 'app:e.desktop']);
    final saved = await savedWhen(
      home,
      (saved) => (saved['landscape']! as List).contains('app:e.desktop'),
    );
    expect(saved['landscape'], ['app:e.desktop', ..._landscape.skip(1)]);
  });

  test(
    'an app hidden and shown again goes back in both orientations',
    () async {
      final (home, controller, container) = await _phone();
      // Hide app takes the app out of the catalog, then puts it back.
      final place = HomeGridRemoval.remove(
        _read(container).slots,
        'app:files.desktop',
      )!.removal;
      await home.uninstall(['files']);
      await controller.refreshDesktopApps();
      expect(_read(container).holds('app:files.desktop'), isFalse);
      final hidden = await savedWhen(
        home,
        (saved) => !(saved['landscape']! as List).toString().contains('files'),
      );
      expect((hidden['landscape']! as List)[2], {
        'id': 'folder:x',
        'name': 'Folder',
        'apps': ['app:c.desktop'],
      });
      await home.install(['files']);
      await controller.refreshDesktopApps();
      expect(
        _read(container).apps.map((app) => app.id),
        contains('app:files.desktop'),
      );
      controller.undoRemoval(place, 16);
      final back = await savedWhen(home, _has('landscape', _landscape));
      expect(back['landscape'], _landscape);
      expect(back['portrait'], _portrait);
    },
  );

  test('a home emptied in both orientations stays empty through starts, '
      'turns and new apps, and the drawer lists every app', () async {
    final home = await testHome();
    await home.install(['a', 'b']);
    await home.save({
      'version': 6,
      'portrait': <Object?>[],
      'landscape': <Object?>[],
      'pages': {'portrait': 1, 'landscape': 1},
      'drawer': true,
      'sharedBottomRow': false,
      'addNewApps': false,
      'seen': ['app:a.desktop', 'app:b.desktop'],
    });
    final (container, state) = await home.start();
    expect(state.slots, isEmpty);
    expect(state.drawer, isTrue);
    expect(state.apps.map((app) => app.id), ['app:a.desktop', 'app:b.desktop']);
    final controller = container.read(homeGridControllerProvider.notifier);
    controller.arrange(HomeOrientation.portrait, 16);
    controller.arrange(HomeOrientation.landscape, 24);
    controller.conform();
    controller.arrange(HomeOrientation.portrait, 16);
    await home.install(['c']);
    await controller.refreshDesktopApps();
    expect(_read(container).slots, isEmpty);
    expect(_read(container).apps, hasLength(3));
    final saved = await savedWhen(
      home,
      (saved) => (saved['seen']! as List).contains('app:c.desktop'),
    );
    expect(saved['portrait'], isEmpty);
    expect(saved['landscape'], isEmpty);
    expect(saved['addNewApps'], isFalse);
    expect(saved['drawer'], isTrue);
    final (_, again) = await home.start();
    expect(again.slots, isEmpty);
  });
}

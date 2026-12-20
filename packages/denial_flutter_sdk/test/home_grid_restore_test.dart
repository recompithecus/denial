import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_test/flutter_test.dart';

DesktopApp _app(String id) => DesktopApp(
  id: id,
  name: id,
  exec: id,
  desktopPath: '/usr/share/applications/$id.desktop',
  categories: const <String>[],
);

HomeGridItem _item(String id) => HomeGridItem.app(_app(id));

List<String?> _ids(List<HomeGridItem?> slots) => [
  for (final item in slots) item?.id,
];

Map<String, HomeGridItem> _catalog(List<String> ids) =>
    HomeGridRestore.catalogItems([for (final id in ids) _app(id)], const []);

Map<String, HomeGridItem> _withClock(Map<String, HomeGridItem> catalog) => {
  ...catalog,
  HomeGridItem.clockId: HomeGridItem.clock(),
};

void main() {
  const pageSize = 16;

  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  group('restoring a saved layout', () {
    test('restore folders, drop missing apps and dissolve a lone app', () {
      final slots = HomeGridRestore.restoreSlots(const [
        HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
        null,
        HomeLayoutSlot(
          id: 'folder:x',
          name: 'Tools',
          children: ['app:a', 'app:b'],
        ),
        HomeLayoutSlot(
          id: 'folder:y',
          name: 'Gone',
          children: ['app:c', 'app:uninstalled'],
        ),
      ], _withClock(_catalog(['a', 'b', 'c', 'd'])));
      // app:d is in the catalog, not on home: it stays off home.
      expect(_ids(slots), ['widget:clock', null, 'folder:x', 'app:c']);
      expect(slots[2]!.folderName, 'Tools');
    });

    test('a home the user emptied stays empty, clock included', () {
      final slots = HomeGridRestore.restoreSlots(
        const [],
        _withClock(_catalog(['a', 'b'])),
      );
      expect(slots, isEmpty);
      final placed = HomeGridRestore.placeNewApps(slots, _catalog(['a', 'b']), {
        'app:a',
        'app:b',
      }, add: true);
      expect(placed.slots, isEmpty);
    });

    test('a layout from before home kept its seen apps shows as it did', () {
      // Version 5 saved every app, as home put each missing one back.
      const saved = [
        HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
        null,
        HomeLayoutSlot(id: 'app:b'),
        HomeLayoutSlot(id: 'folder:x', name: 'Tools', children: ['app:a']),
        HomeLayoutSlot(id: 'app:c'),
      ];
      final catalog = _catalog(['a', 'b', 'c']);
      final restored = HomeGridRestore.placeNewApps(
        HomeGridRestore.restoreSlots(
          saved,
          _withClock(catalog),
          placeMissing: true,
        ),
        catalog,
        const {},
        add: true,
      );
      expect(_ids(restored.slots), [
        'widget:clock',
        null,
        'app:b',
        'app:a',
        'app:c',
      ]);
      expect(restored.seen, {'app:a', 'app:b', 'app:c'});
    });

    test('an old layout missing an app gets it once, as before', () {
      final catalog = _catalog(['a', 'b']);
      final slots = HomeGridRestore.restoreSlots(
        const [HomeLayoutSlot(id: 'app:a')],
        _withClock(catalog),
        placeMissing: true,
      );
      expect(_ids(slots), ['app:a', 'widget:clock', null, 'app:b']);
    });

    test('a refresh removes uninstalled apps and never adds one', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b'), _item('c')],
      );
      final slots = HomeGridRestore.refreshSlots([
        folder,
      ], _catalog(['a', 'c', 'd']));
      expect(_ids(slots), ['folder:x']);
      expect(slots.single!.folderApps.map((item) => item.id), [
        'app:a',
        'app:c',
      ]);
    });
  });

  group('new apps', () {
    test('an app the user took off home never comes back', () {
      final placed = HomeGridRestore.placeNewApps(
        [_item('a')],
        _catalog(['a', 'b']),
        {'app:a', 'app:b'},
        add: true,
      );
      expect(_ids(placed.slots), ['app:a']);
    });

    test('with adding on, an app home has not seen goes after the last', () {
      final placed = HomeGridRestore.placeNewApps(
        [_item('a'), null, null, _item('b')],
        _catalog(['a', 'b', 'c']),
        {'app:a', 'app:b'},
        add: true,
      );
      expect(_ids(placed.slots), ['app:a', null, null, 'app:b', 'app:c']);
      expect(placed.seen, {'app:a', 'app:b', 'app:c'});
    });

    test('with adding off, a new app stays off home and is seen', () {
      final placed = HomeGridRestore.placeNewApps(
        [_item('a')],
        _catalog(['a', 'c']),
        {'app:a'},
        add: false,
      );
      expect(_ids(placed.slots), ['app:a']);
      expect(placed.seen, {'app:a', 'app:c'});
      // Turning adding on later does not bring it: it is no longer new.
      expect(
        _ids(
          HomeGridRestore.placeNewApps(
            placed.slots,
            _catalog(['a', 'c']),
            placed.seen,
            add: true,
          ).slots,
        ),
        ['app:a'],
      );
    });
  });

  group('orientations', () {
    test('the other layout drops what home dropped and gains what it '
        'gained', () {
      const landscape = [
        HomeLayoutSlot(id: 'app:a'),
        HomeLayoutSlot(id: 'folder:x', name: 'F', children: ['app:b', 'app:c']),
        HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
      ];
      final synced = HomeOrientationLayouts.syncLayout(landscape, {
        'app:a',
        'app:c',
        'app:d',
      });
      expect(
        [for (final slot in synced) slot?.id],
        ['app:a', 'folder:x', null, 'app:d'],
      );
      expect(synced[1]!.children, ['app:c']);
      expect(
        HomeOrientationLayouts.syncLayout(synced, {'app:a', 'app:c', 'app:d'}),
        same(synced),
      );
    });

    test('an empty home stays empty in the other orientation', () {
      final landscape = HomeOrientationLayouts.syncLayout(const [
        HomeLayoutSlot(id: 'app:a'),
        HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
      ], HomeGridRestore.itemsOn(const []).keys.toSet());
      final slots = HomeGridRestore.restoreSlots(
        landscape,
        HomeGridRestore.itemsOn(const []),
        placeMissing: true,
      );
      expect(slots, isEmpty);
    });

    test('switching takes the items home holds, not the catalog', () {
      final slots = HomeGridRestore.restoreSlots(
        const [HomeLayoutSlot(id: 'app:b'), HomeLayoutSlot(id: 'app:a')],
        HomeGridRestore.itemsOn([_item('a')]),
        placeMissing: true,
      );
      expect(_ids(slots), [null, 'app:a']);
    });
  });

  group('taking items off home', () {
    test('an app leaves its folder and goes back to its place', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b'), _item('c')],
      );
      final removed = HomeGridRemoval.remove([folder], 'app:b')!;
      expect(removed.slots.single!.folderApps.map((app) => app.id), [
        'app:a',
        'app:c',
      ]);
      final back = HomeGridRemoval.putBack(
        removed.slots,
        removed.removal,
        pageSize,
      )!;
      expect(back.single!.folderApps.map((app) => app.id), [
        'app:a',
        'app:b',
        'app:c',
      ]);
    });

    test('putting back remakes a folder that dissolved', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b')],
      );
      final removed = HomeGridRemoval.remove([null, folder], 'app:a')!;
      expect(_ids(removed.slots), [null, 'app:b']);
      final back = HomeGridRemoval.putBack(
        removed.slots,
        removed.removal,
        pageSize,
      )!;
      expect(back[1]!.id, 'folder:x');
      expect(back[1]!.folderApps.map((app) => app.id), ['app:a', 'app:b']);
    });

    test('an app goes back to its cell, or the nearest free one', () {
      final removed = HomeGridRemoval.remove([
        _item('a'),
        _item('b'),
      ], 'app:a')!;
      expect(_ids(removed.slots), [null, 'app:b']);
      final taken = [_item('c'), _item('b')];
      expect(_ids(HomeGridRemoval.putBack(taken, removed.removal, pageSize)!), [
        'app:c',
        'app:b',
        'app:a',
      ]);
      expect(
        HomeGridRemoval.putBack([_item('a')], removed.removal, pageSize),
        isNull,
      );
    });
  });

  group('reach', () {
    test('an app off home is reachable only with the drawer on', () {
      final state = HomeGridState(
        slots: [_item('a')],
        catalog: [_item('a'), _item('b')],
      );
      expect(state.appsOffHome.map((app) => app.id), ['app:b']);
      expect(state.everyAppReachable, isFalse);
      expect(state.copyWith(drawer: true).everyAppReachable, isTrue);
      final full = state.copyWith(slots: [_item('a'), _item('b')]);
      expect(full.everyAppReachable, isTrue);
      expect(full.copyWith(addNewApps: false).everyAppReachable, isFalse);
    });
  });

  group('saved choices', () {
    test('seen apps and adding new apps survive a restart', () async {
      final home = await Directory.systemTemp.createTemp('home-layout');
      addTearDown(() => home.delete(recursive: true));
      final repository = HomeLayoutRepository(
        paths: RuntimePaths(environment: {'HOME': home.path}),
      );
      await repository.saveLayouts(
        const HomeSavedLayouts(
          layouts: {HomeOrientation.portrait: []},
          drawer: true,
          addNewApps: false,
          seen: {'app:b', 'app:a'},
        ),
      );
      final saved = await repository.readSavedLayouts();
      expect(saved.layouts[HomeOrientation.portrait], isEmpty);
      expect(saved.addNewApps, isFalse);
      expect(saved.seen, {'app:a', 'app:b'});
    });

    test('saves made at once land whole, the last one last', () async {
      final home = await Directory.systemTemp.createTemp('home-layout');
      addTearDown(() => home.delete(recursive: true));
      final repository = HomeLayoutRepository(
        paths: RuntimePaths(environment: {'HOME': home.path}),
      );
      // Longest first: a short save over a long one left its tail behind.
      await Future.wait([
        for (var count = 40; count >= 1; count -= 1)
          repository.saveLayouts(
            HomeSavedLayouts(
              layouts: {
                HomeOrientation.portrait: [
                  for (var i = 0; i < count; i += 1)
                    HomeLayoutSlot(id: 'app:$i'),
                ],
              },
            ),
          ),
      ]);
      final saved = await repository.readSavedLayouts();
      expect(saved.layouts[HomeOrientation.portrait]!.map((s) => s?.id), [
        'app:0',
      ]);
    });

    test('a version 5 file has no seen apps and adds new apps', () async {
      final home = await Directory.systemTemp.createTemp('home-layout');
      addTearDown(() => home.delete(recursive: true));
      final paths = RuntimePaths(environment: {'HOME': home.path});
      await (await paths.layoutFile()).writeAsString(
        '{"version": 5, "portrait": ["app:a"], "drawer": true}',
      );
      final saved = await HomeLayoutRepository(paths: paths).readSavedLayouts();
      expect(saved.seen, isNull);
      expect(saved.addNewApps, isTrue);
    });
  });
}

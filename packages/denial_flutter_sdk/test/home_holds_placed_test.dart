import 'dart:convert';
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

List<String?> _ids(List<HomeGridItem?> slots) => [
  for (final item in slots) item?.id,
];

Future<(HomeLayoutRepository, File)> _repository() async {
  final home = await Directory.systemTemp.createTemp('home-layout');
  addTearDown(() => home.delete(recursive: true));
  final paths = RuntimePaths(environment: {'HOME': home.path});
  return (HomeLayoutRepository(paths: paths), await paths.layoutFile());
}

void main() {
  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  group('the clock', () {
    test('a saved layout without the clock stays without it', () {
      final slots = HomeGridLayout.initialSlotsForApps(
        [_app('a')],
        const [],
        const [null, HomeLayoutSlot(id: 'app:a')],
      );
      expect(_ids(slots), [null, 'app:a']);
    });

    test('a home with no layout yet starts with the clock', () {
      final slots = HomeGridLayout.initialSlotsForApps(
        [_app('a')],
        const [],
        null,
      );
      expect(_ids(slots), contains(HomeGridItem.clockId));
    });

    test('an emptied layout stays empty when every app is off home', () {
      final slots = HomeGridLayout.initialSlotsForApps(
        [_app('a'), _app('b')],
        const [],
        const [null, null],
        offHome: {'app:a', 'app:b'},
      );
      expect(_ids(slots).whereType<String>(), isEmpty);
    });
  });

  group('a layout the integration fork saved', () {
    test('its seen apps that no layout places are off home', () async {
      final (repository, file) = await _repository();
      await file.writeAsString(
        jsonEncode({
          'version': 6,
          'portrait': [null, 'app:a', null, 'app:b'],
          'landscape': [
            {
              'id': 'folder:x',
              'name': 'Games',
              'apps': ['app:c', 'app:d'],
            },
          ],
          'drawer': true,
          'sharedBottomRow': false,
          'addNewApps': false,
          'seen': ['app:a', 'app:b', 'app:c', 'app:d', 'app:e', 'app:f'],
        }),
      );
      final saved = await repository.readSavedLayouts();
      expect(saved.offHome, ['app:e', 'app:f']);
      expect(saved.newAppsOnHome, isFalse);
      expect(saved.drawer, isTrue);
      expect(saved.layouts[HomeOrientation.portrait]!.map((s) => s?.id), [
        null,
        'app:a',
        null,
        'app:b',
      ]);
    });

    test('its addNewApps true and upstream files read as before', () async {
      final (repository, file) = await _repository();
      await file.writeAsString(
        jsonEncode({
          'version': 6,
          'portrait': ['app:a'],
          'drawer': true,
          'addNewApps': true,
          'seen': ['app:a', 'app:b'],
        }),
      );
      var saved = await repository.readSavedLayouts();
      expect(saved.offHome, ['app:b']);
      expect(saved.newAppsOnHome, isTrue);

      await file.writeAsString(
        jsonEncode({
          'version': 6,
          'portrait': ['app:a'],
          'drawer': true,
          'offHome': ['app:c'],
          'seen': ['app:a', 'app:b'],
        }),
      );
      saved = await repository.readSavedLayouts();
      expect(saved.offHome, ['app:c']);
      expect(saved.newAppsOnHome, isTrue);
    });

    test('the next save writes offHome and newAppsOnHome', () async {
      final (repository, file) = await _repository();
      await repository.saveLayouts(
        const HomeSavedLayouts(
          layouts: {
            HomeOrientation.portrait: [HomeLayoutSlot(id: 'app:a')],
          },
          drawer: true,
          offHome: ['app:b'],
          newAppsOnHome: false,
        ),
      );
      final written = jsonDecode(await file.readAsString()) as Map;
      expect(written['offHome'], ['app:b']);
      expect(written['newAppsOnHome'], isFalse);
      expect(written.containsKey('seen'), isFalse);
    });
  });

  test('saves made at once land whole, the last one last', () async {
    final (repository, file) = await _repository();
    // Longest first: a short save over a long one left its tail behind.
    await Future.wait([
      for (var count = 40; count >= 1; count -= 1)
        repository.saveLayouts(
          HomeSavedLayouts(
            layouts: {
              HomeOrientation.portrait: [
                for (var i = 0; i < count; i += 1) HomeLayoutSlot(id: 'app:$i'),
              ],
            },
          ),
        ),
    ]);
    final saved = await repository.readSavedLayouts();
    expect(saved.layouts[HomeOrientation.portrait]!.map((s) => s?.id), [
      'app:0',
    ]);
    expect(File('${file.path}.next').existsSync(), isFalse);
  });
}

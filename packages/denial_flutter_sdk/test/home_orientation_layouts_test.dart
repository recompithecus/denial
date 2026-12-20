import 'dart:io';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_test/flutter_test.dart';

const _portrait = HomeOrientation.portrait;
const _landscape = HomeOrientation.landscape;

/// A layout as ids, a folder as `id[child,child]`.
List<String?> _shape(List<HomeLayoutSlot?>? layout) => [
  for (final slot in layout ?? const <HomeLayoutSlot?>[])
    switch (slot) {
      null => null,
      HomeLayoutSlot(:final children?) => '${slot.id}[${children.join(',')}]',
      _ => slot.id,
    },
];

const _folder = HomeLayoutSlot(
  id: 'folder:x',
  name: 'Folder',
  children: ['app:c', 'app:files', 'app:d'],
);

/// Simon's phone, smaller: each orientation has its own arrangement.
HomeOrientationLayouts _phone() => HomeOrientationLayouts({
  _portrait: const [
    HomeLayoutSlot(id: 'app:camera'),
    HomeLayoutSlot(id: 'app:files'),
    HomeLayoutSlot(id: 'app:c'),
    HomeLayoutSlot(id: 'app:d'),
    HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
  ],
  _landscape: const [
    HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
    null,
    _folder,
    null,
    HomeLayoutSlot(id: 'app:camera'),
  ],
});

List<HomeLayoutSlot?> _without(List<HomeLayoutSlot?> layout, String id) => [
  for (final slot in layout) slot?.id == id ? null : slot,
];

void main() {
  group('an item that leaves home and comes back', () {
    test('goes back to each orientation\'s own cell and folder', () {
      final layouts = _phone();
      final before = _shape(layouts[_landscape]);
      var portrait = layouts[_portrait]!;
      portrait = _without(_without(portrait, 'app:files'), 'app:camera');
      layouts.update(_portrait, portrait);
      expect(_shape(layouts[_landscape]), [
        'widget:clock',
        null,
        'folder:x[app:c,app:d]',
        null,
        null,
      ]);
      expect(layouts.placeOf(_landscape, 'app:camera')!.index, 4);
      expect(layouts.placeOf(_landscape, 'app:files')!.folderPosition, 1);
      expect(layouts.placeOf(_portrait, 'app:files')!.index, 1);

      // Undo, or Add to home, in portrait.
      layouts.update(_portrait, _phone()[_portrait]!);
      expect(_shape(layouts[_landscape]), before);
      expect(layouts.placeOf(_landscape, 'app:camera'), isNull);
      expect(layouts.placeOf(_portrait, 'app:files'), isNull);
    });

    test('a folder taken off whole comes back whole, in its order', () {
      final layouts = _phone();
      layouts.update(_landscape, [
        for (final slot in layouts[_landscape]!)
          slot?.id == 'folder:x' ? null : slot,
      ]);
      expect(_shape(layouts[_portrait]), [
        'app:camera',
        null,
        null,
        null,
        'widget:clock',
      ]);
      expect(layouts.placeOf(_portrait, 'app:c')!.index, 2);
      // Undo in landscape puts the folder back; portrait follows.
      layouts.update(_landscape, _phone()[_landscape]!);
      expect(_shape(layouts[_portrait]), _shape(_phone()[_portrait]));
    });

    test('an app goes back into its folder after the folder dissolved', () {
      final layouts = HomeOrientationLayouts({
        _portrait: const [
          HomeLayoutSlot(id: 'app:a'),
          HomeLayoutSlot(id: 'app:b'),
        ],
        _landscape: const [
          null,
          HomeLayoutSlot(
            id: 'folder:x',
            name: 'F',
            children: ['app:a', 'app:b'],
          ),
        ],
      });
      layouts.update(_portrait, const [null, HomeLayoutSlot(id: 'app:b')]);
      // Shown in landscape, a folder of one app became that app.
      layouts.update(_landscape, const [null, HomeLayoutSlot(id: 'app:b')]);
      layouts.update(_portrait, const [
        HomeLayoutSlot(id: 'app:a'),
        HomeLayoutSlot(id: 'app:b'),
      ]);
      expect(_shape(layouts[_landscape]), [null, 'folder:x[app:a,app:b]']);
      expect(layouts[_landscape]![1]!.name, 'F');
    });

    test('an item whose cell is taken, or that the orientation never had, '
        'goes in the first free cell', () {
      final layouts = _phone();
      layouts.update(_portrait, _without(layouts[_portrait]!, 'app:camera'));
      // The user fills camera's landscape cell, then adds camera in portrait
      // with a new app.
      final landscape = [...layouts[_landscape]!];
      landscape[4] = const HomeLayoutSlot(id: 'app:d');
      landscape[2] = const HomeLayoutSlot(
        id: 'folder:x',
        name: 'Folder',
        children: ['app:c', 'app:files'],
      );
      layouts.update(_landscape, landscape);
      layouts.update(_portrait, [
        ...layouts[_portrait]!,
        const HomeLayoutSlot(id: 'app:camera'),
        const HomeLayoutSlot(id: 'app:new'),
      ]);
      expect(_shape(layouts[_landscape]), [
        'widget:clock',
        'app:camera',
        'folder:x[app:c,app:files]',
        'app:new',
        'app:d',
      ]);
    });

    test('a widget keeps its size', () {
      final layouts = _phone();
      layouts.update(_portrait, _without(layouts[_portrait]!, 'widget:clock'));
      expect(layouts[_landscape]![0], isNull);
      layouts.update(_portrait, _phone()[_portrait]!);
      expect(layouts[_landscape]![0]!.colSpan, 2);
    });
  });

  group('syncLayout', () {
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
      expect(_shape(synced), ['app:a', 'folder:x[app:c]', 'app:d']);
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
  });

  test('only HomeOrientationLayouts changes another orientation\'s layout', () {
    // A guard: an edit that reaches one orientation's layout by itself is
    // the defect this part fixes. Each other launcher file goes through it.
    final dir = Directory('lib/src/launcher');
    final offenders = [
      for (final file in dir.listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') &&
            !file.path.endsWith('home_orientation_layouts.dart') &&
            !file.path.endsWith('home_layout_repository.dart') &&
            RegExp(r'Map<HomeOrientation,\s*List<HomeLayoutSlot\?>>')
                .hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
  });
}

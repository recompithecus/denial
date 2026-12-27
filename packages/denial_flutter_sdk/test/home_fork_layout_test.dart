// Upstream's home controller reading a layout.json that the integration
// fork's home wrote (version 6 with `seen` and `addNewApps`), as asama's is.
import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_fixture.dart';

List<String> _ids(Iterable<HomeGridItem> items) => [
  for (final item in items) item.id,
];

void main() {
  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  test('a home with three apps keeps only them through starts, turns and '
      'new apps', () async {
    final home = await testHome();
    await home.install(['a', 'b', 'c', 'd', 'e']);
    final portrait = [null, null, 'app:a.desktop', 'app:b.desktop'];
    final landscape = ['app:b.desktop', 'app:a.desktop'];
    await home.save({
      'version': 6,
      'portrait': portrait,
      'landscape': landscape,
      'pages': {'portrait': 1, 'landscape': 1},
      'drawer': true,
      'sharedBottomRow': false,
      'addNewApps': false,
      'seen': [
        for (final id in ['a', 'b', 'c', 'd', 'e', 'gone']) 'app:$id.desktop',
      ],
    });
    final (container, state) = await home.start();
    expect(slotIds(state), portrait);
    expect(slotIds(state), isNot(contains(HomeGridItem.clockId)));
    expect(_ids(state.offHome), [
      'app:c.desktop',
      'app:d.desktop',
      'app:e.desktop',
    ]);
    expect(state.newAppsOnHome, isFalse);

    final controller = container.read(homeGridControllerProvider.notifier);
    controller.arrange(HomeOrientation.portrait, 16);
    controller.arrange(HomeOrientation.landscape, 24);
    expect(slotIds(container.read(homeGridControllerProvider).value!), [
      ...landscape,
    ]);
    controller.arrange(HomeOrientation.portrait, 16);
    expect(
      slotIds(container.read(homeGridControllerProvider).value!),
      portrait,
    );

    // A new app waits in the drawer.
    await home.install(['f']);
    await controller.refreshDesktopApps();
    final refreshed = container.read(homeGridControllerProvider).value!;
    expect(slotIds(refreshed), portrait);
    expect(_ids(refreshed.offHome), contains('app:f.desktop'));

    final saved = await savedWhen(home, (saved) => saved['offHome'] != null);
    expect(saved['portrait'], portrait);
    expect(saved['landscape'], landscape);
    expect(saved['newAppsOnHome'], isFalse);

    final (_, again) = await home.start();
    expect(slotIds(again), portrait);
  });

  test('an emptied home stays empty, without the clock', () async {
    final home = await testHome();
    await home.install(['a', 'b']);
    await home.save({
      'version': 6,
      'portrait': <Object?>[],
      'landscape': <Object?>[],
      'drawer': true,
      'addNewApps': false,
      'seen': ['app:a.desktop', 'app:b.desktop'],
    });
    final (container, state) = await home.start();
    expect(slotIds(state).whereType<String>(), isEmpty);
    final controller = container.read(homeGridControllerProvider.notifier);
    controller.arrange(HomeOrientation.portrait, 16);
    controller.arrange(HomeOrientation.landscape, 24);
    expect(
      slotIds(container.read(homeGridControllerProvider).value!)
          .whereType<String>(),
      isEmpty,
    );
    expect(_ids(state.offHome), ['app:a.desktop', 'app:b.desktop']);
  });
}

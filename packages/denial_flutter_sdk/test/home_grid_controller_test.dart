import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_fixture.dart';

void main() {
  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  test('a first start puts the clock and every app on home', () async {
    final home = await testHome();
    await home.install(['a', 'b']);
    final (_, state) = await home.start();
    expect(slotIds(state), [
      'widget:clock',
      null,
      'app:a.desktop',
      'app:b.desktop',
    ]);
    expect(state.apps.map((app) => app.id), ['app:a.desktop', 'app:b.desktop']);
    final saved = await savedLayout(home);
    expect(saved['version'], 6);
    expect(saved['seen'], ['app:a.desktop', 'app:b.desktop']);
  });

  test('an upgraded layout keeps every id in its cell', () async {
    final home = await testHome();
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
    expect(slotIds(state), ['widget:clock', null, 'app:c.desktop', 'folder:x']);
    final saved = await savedLayout(home);
    expect(saved['portrait'], portrait);
    expect(saved['seen'], ['app:a.desktop', 'app:b.desktop', 'app:c.desktop']);
    expect(saved['addNewApps'], isTrue);
  });

  test('an empty home survives a restart and an orientation change, while '
      'the drawer lists every app', () async {
    final home = await testHome();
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
    await savedLayout(home);
    final (_, again) = await home.start();
    expect(again.slots, isEmpty);
  });

  group('every app stays reachable', () {
    Future<(HomeGridController, ProviderContainer)> drawerOff(
      TestHome home,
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
      final (controller, container) = await drawerOff(await testHome());
      final removal = controller.removeFromHome('app:b.desktop')!;
      expect(removal.drawerTurnedOn, isTrue);
      expect(read(container).drawer, isTrue);
      expect(slotIds(read(container)), ['app:a.desktop', null]);
      controller.undoRemoval(removal, 16);
      expect(read(container).drawer, isFalse);
      expect(slotIds(read(container)), ['app:a.desktop', 'app:b.desktop']);
    });

    test('keeping new apps off home turns the drawer on', () async {
      final (controller, container) = await drawerOff(await testHome());
      expect(controller.setAddNewApps(false), isTrue);
      expect(read(container).drawer, isTrue);
    });

    test('the drawer turns off only once every app is on home', () async {
      final (controller, container) = await drawerOff(await testHome());
      controller.removeFromHome('app:a.desktop');
      expect(controller.setDrawer(false), HomeDrawerChange.needsPutBack);
      expect(read(container).drawer, isTrue);
      expect(controller.setDrawer(false, putBack: true), HomeDrawerChange.done);
      expect(read(container).drawer, isFalse);
      expect(read(container).appsOffHome, isEmpty);
      expect(read(container).everyAppReachable, isTrue);
    });

    test('a hand-edited file cannot hide an app', () async {
      final home = await testHome();
      await home.install(['a', 'b']);
      await home.save({
        'version': 6,
        'portrait': ['app:a.desktop'],
        'drawer': false,
        'addNewApps': false,
        'seen': ['app:a.desktop', 'app:b.desktop'],
      });
      final (_, state) = await home.start();
      expect(slotIds(state), ['app:a.desktop']);
      expect(state.drawer, isTrue);
    });
  });
}

// Undo after Hide app puts the app back where each
// orientation had it.
import 'package:denial_flutter_sdk/applications.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_fixture.dart';

void main() {
  setUp(() {
    HomeGridLayout.columns = 4;
    HomeGridLayout.rows = 0;
    HomeGridLayout.sharedBottomRow = false;
  });

  Future<(HomeGridController, List<String?> Function())> start() async {
    final home = await testHome();
    await home.install(['a', 'b', 'c']);
    await home.save({
      'version': 6,
      'portrait': [null, 'app:a.desktop', 'app:b.desktop', 'app:c.desktop'],
      'landscape': [
        'app:c.desktop',
        null,
        null,
        'app:a.desktop',
        'app:b.desktop',
      ],
      'drawer': true,
    });
    final (container, _) = await home.start();
    final controller = container.read(homeGridControllerProvider.notifier);
    controller.arrange(HomeOrientation.portrait, 16);
    return (
      controller,
      () => slotIds(container.read(homeGridControllerProvider).value!),
    );
  }

  test('Undo in the same orientation puts the app back in its cell', () async {
    final (controller, ids) = await start();
    final place = controller.placeOf('app:a.desktop')!;
    controller.removeFromHome('app:a.desktop');
    expect(ids(), [null, null, 'app:b.desktop', 'app:c.desktop']);
    controller.restoreToHome(place);
    expect(ids(), [null, 'app:a.desktop', 'app:b.desktop', 'app:c.desktop']);
    controller.arrange(HomeOrientation.landscape, 24);
    expect(ids(), [
      'app:c.desktop',
      null,
      null,
      'app:a.desktop',
      'app:b.desktop',
    ]);
  });

  test('Undo after a turn puts the app back in both orientations', () async {
    final (controller, ids) = await start();
    final place = controller.placeOf('app:a.desktop')!;
    controller.removeFromHome('app:a.desktop');
    // The phone turns before Undo: landscape is saved without the app.
    controller.arrange(HomeOrientation.landscape, 24);
    expect(ids(), isNot(contains('app:a.desktop')));
    controller.restoreToHome(place);
    expect(ids()[3], 'app:a.desktop');
    controller.arrange(HomeOrientation.portrait, 16);
    expect(ids(), [null, 'app:a.desktop', 'app:b.desktop', 'app:c.desktop']);
  });
}

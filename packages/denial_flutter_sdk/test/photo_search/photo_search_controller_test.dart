import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_photo_service.dart';

const _ms = Duration(milliseconds: 1);

/// The test's fake clock: timers and delays fire as it moves.
Future<void> _elapse(WidgetTester tester, Duration duration) async {
  await tester.pump(duration);
  await tester.pump();
}

Future<(PhotoSearchController, FakePhotoService)> _started(
  WidgetTester tester,
) async {
  final service = FakePhotoService()
    ..answers['dog'] = PhotoAnswer(PhotoSearchStatus.ok, [hit('a'), hit('b')])
    ..answers['dogs'] = PhotoAnswer(PhotoSearchStatus.ok, [hit('c')]);
  final controller = PhotoSearchController(() async => service);
  addTearDown(controller.dispose);
  await controller.start();
  return (controller, service);
}

void main() {
  testWidgets('without the service nothing is asked and photos stay off', (
    tester,
  ) async {
    final controller = PhotoSearchController(() async => null);
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.available, isFalse);
    controller.query('dog');
    await _elapse(tester, const Duration(seconds: 1));
    expect(controller.results.asked, isNull);
  });

  testWidgets('photos are asked once, after a 150 ms pause in typing, from '
      'three letters', (tester) async {
    final (controller, service) = await _started(tester);
    controller.query('d');
    controller.query('do');
    expect(controller.results.asked, isNull);
    controller.query('dog');
    await _elapse(tester, _ms * 149);
    expect(service.asked, isEmpty);
    expect(controller.results.pending, isTrue);
    await _elapse(tester, _ms * 10);
    expect(service.asked, ['search:dog:50']);
    expect(controller.results.pending, isFalse);
    expect(controller.results.hits.length, 2);
  });

  testWidgets('a late answer to an older query never shows', (tester) async {
    final (controller, service) = await _started(tester);
    service.latency = _ms * 500;
    controller.query('dog');
    await _elapse(tester, _ms * 200); // "dog" is out, its answer on its way
    service.latency = _ms * 4;
    controller.query('dogs');
    await _elapse(tester, _ms * 1000);
    expect(service.asked, ['search:dog:50', 'search:dogs:50']);
    expect(controller.results.hits.map((h) => h.path), [hit('c').path]);
  });

  testWidgets('while a new answer is on its way the old photos stay, '
      'pending; empty places only after 300 ms with nothing to show', (
    tester,
  ) async {
    final (controller, service) = await _started(tester);
    controller.query('dog');
    await _elapse(tester, _ms * 200);
    service.latency = const Duration(milliseconds: 1500); // a cold model
    controller.query('dogs');
    await _elapse(tester, _ms * 600);
    expect(controller.results.pending, isTrue);
    expect(controller.results.hits.length, 2);
    expect(controller.results.late, isFalse, reason: 'old photos show');
    await _elapse(tester, const Duration(seconds: 2));
    controller.clear();
    controller.query('dog');
    await _elapse(tester, _ms * 440);
    expect(controller.results.late, isFalse);
    await _elapse(tester, _ms * 20);
    expect(controller.results.late, isTrue);
    await _elapse(tester, const Duration(seconds: 2));
    expect(controller.results.late, isFalse);
    expect(controller.results.hits.length, 2);
  });

  testWidgets('Changed is coalesced: one State, and the current search '
      'again', (tester) async {
    final (controller, service) = await _started(tester);
    controller.query('dog');
    await _elapse(tester, _ms * 200);
    final states = service.stateCalls;
    service
      ..change()
      ..change()
      ..change();
    await _elapse(tester, _ms * 400);
    expect(service.stateCalls, states + 1);
    expect(service.asked, ['search:dog:50', 'search:dog:50']);
  });

  testWidgets('clearing cancels at the service and forgets the photos', (
    tester,
  ) async {
    final (controller, service) = await _started(tester);
    controller.query('dog');
    await _elapse(tester, _ms * 200);
    controller.clear();
    expect(service.cancels, 1);
    expect(controller.results.asked, isNull);
    expect(controller.results.hits, isEmpty);
  });

  testWidgets('locked: nothing is asked and nothing kept', (tester) async {
    final (controller, service) = await _started(tester);
    controller.query('dog');
    await _elapse(tester, _ms * 200);
    controller.enabled = false;
    expect(controller.results.hits, isEmpty);
    controller.query('dogs');
    await _elapse(tester, _ms * 400);
    expect(service.asked, ['search:dog:50']);
  });

  testWidgets('More like this asks at once, without the typing pause', (
    tester,
  ) async {
    final (controller, service) = await _started(tester);
    controller.similar('/p/a.jpg');
    await _elapse(tester, _ms * 5);
    expect(service.asked, ['similar:/p/a.jpg']);
    expect(controller.results.asked!.isSimilar, isTrue);
    expect(controller.results.pending, isFalse);
  });

  testWidgets('the index state follows State() at start', (tester) async {
    final (controller, _) = await _started(tester);
    expect(controller.indexState.total, 4);
  });
}

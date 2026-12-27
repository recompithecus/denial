import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/photo_search.dart';
import 'package:denial_flutter_sdk/src/photo_search/photo_search_service.dart'
    show decodeAnswer;
import 'package:flutter_test/flutter_test.dart';

import 'fake_photo_bus.dart';

DBusValue _hits(List<(String, double, String, String)> list) =>
    DBusArray(DBusSignature('(sdss)'), [
      for (final (path, score, kind, word) in list)
        DBusStruct([
          DBusString(path),
          DBusDouble(score),
          DBusString(kind),
          DBusString(word),
        ]),
    ]);

void main() {
  test('a reply keeps hits in order with their kind and word', () {
    final answer = decodeAnswer([
      const DBusString('ok'),
      _hits([
        ('/p/a.jpg', 1, 'text', 'Trail'),
        ('/p/b.jpg', 0.31, 'description', ''),
      ]),
    ]);
    expect(answer.status, PhotoSearchStatus.ok);
    expect(answer.hits.map((hit) => hit.path), ['/p/a.jpg', '/p/b.jpg']);
    expect(answer.hits.first.kind, PhotoHitKind.text);
    expect(answer.hits.first.word, 'Trail');
    expect(answer.closest, isFalse);
  });

  test('only closest hits make a closest answer; a mix keeps the clear '
      'ones', () {
    final closest = decodeAnswer([
      const DBusString('ok'),
      _hits([
        ('/p/a.jpg', 0.2, 'closest', ''),
        ('/p/b.jpg', 0.19, 'closest', ''),
      ]),
    ]);
    expect(closest.closest, isTrue);
    final mixed = decodeAnswer([
      const DBusString('ok'),
      _hits([
        ('/p/a.jpg', 0.2, 'closest', ''),
        ('/p/b.jpg', 0.3, 'description', ''),
      ]),
    ]);
    expect(mixed.hits.map((hit) => hit.path), ['/p/b.jpg']);
    expect(mixed.closest, isFalse);
  });

  test('unknown kinds, relative paths and repeats are dropped; an unknown '
      'status reads as unavailable', () {
    final answer = decodeAnswer([
      const DBusString('exploded'),
      _hits([
        ('/p/a.jpg', 1, 'text', 'x'),
        ('/p/a.jpg', 1, 'text', 'x'),
        ('p/b.jpg', 1, 'text', 'x'),
        ('/p/c.jpg', 1, 'sparkles', ''),
      ]),
    ]);
    expect(answer.status, PhotoSearchStatus.unavailable);
    expect(answer.hits.map((hit) => hit.path), ['/p/a.jpg']);
  });

  test('statuses: busy and unavailable carry text hits only', () {
    expect(PhotoSearchStatus.parse('busy').textOnly, isTrue);
    expect(PhotoSearchStatus.parse('unavailable').textOnly, isTrue);
    expect(PhotoSearchStatus.parse('ok').textOnly, isFalse);
    expect(PhotoSearchStatus.parse('not-found'), PhotoSearchStatus.notFound);
  });

  group('on a private bus', () {
    late DBusServer server;
    late DBusClient serviceBus;
    late DBusClient shellBus;
    late FakePhotoSearchObject fake;

    setUp(() async {
      final (s, address, _) = await privateBus();
      server = s;
      serviceBus = DBusClient(address);
      shellBus = DBusClient(address);
      fake = FakePhotoSearchObject();
      await serviceBus.registerObject(fake);
    });

    tearDown(() async {
      await shellBus.close();
      await serviceBus.close();
      await server.close();
    });

    test('without the name the service counts as not installed', () async {
      expect(await DBusPhotoSearchService.installed(shellBus), isFalse);
      await serviceBus.requestName(DBusPhotoSearchService.name);
      expect(await DBusPhotoSearchService.installed(shellBus), isTrue);
    });

    test('Search, Similar, State and Changed reach the shell', () async {
      await serviceBus.requestName(DBusPhotoSearchService.name);
      fake.answers['trail'] = (
        'unavailable',
        [('/p/sign.jpg', 1.0, 'text', 'Trail')],
      );
      final service = DBusPhotoSearchService(shellBus);
      final answer = await service.search('trail', 50);
      expect(answer.status, PhotoSearchStatus.unavailable);
      expect(answer.hits.single.word, 'Trail');
      expect((await service.similar('/p/x.jpg', 50)).hits, isEmpty);
      expect(
        await service.state(),
        const PhotoIndexState(
          done: 10,
          total: 12,
          textPending: 3,
          charging: false,
        ),
      );
      final changed = service.changed.first;
      // The match is added asynchronously.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await fake.changed();
      await changed.timeout(const Duration(seconds: 2));
      await service.cancel();
      expect(fake.calls, ['Search', 'Similar', 'State', 'Cancel']);
    });

    test('a bus error answers as the service missing, never throws', () async {
      final service = DBusPhotoSearchService(shellBus);
      final answer = await service.search('trail', 50);
      expect(answer.status, PhotoSearchStatus.unavailable);
      expect(answer.hits, isEmpty);
      expect(await service.state(), PhotoIndexState.empty);
    });
  });
}

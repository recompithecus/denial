import 'dart:async';

import 'package:denial_flutter_sdk/launcher.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

LauncherApplication _app(String name, [String more = '']) =>
    LauncherApplication(
      id: name,
      name: name,
      searchableText: '$name $more'.toLowerCase(),
    );

List<String> _names(List<LauncherApplication> apps) => [
  for (final app in apps) app.name,
];

class _Source implements ShellLauncherSource {
  _Source(this.id, this.answer);

  @override
  final String id;
  final FutureOr<List<LauncherResult>> Function(String query) answer;

  @override
  FutureOr<List<LauncherResult>> search(String query) => answer(query);
}

LauncherResult _result(String id) => LauncherResult(
  id: id,
  name: id,
  buildIcon: (_) => const SizedBox(),
  onActivate: () {},
);

void main() {
  group('LauncherSearchIndex', () {
    final apps = [_app('Files', 'folder'), _app('Firefox', 'web browser')];

    test('a blank query finds every application, in order', () {
      final index = LauncherSearchIndex(apps);
      expect(index.match(''), same(apps));
      expect(index.match('   '), same(apps));
    });

    test('matches the searchable text, ignoring case and outer space', () {
      final index = LauncherSearchIndex(apps);
      expect(_names(index.match('  FI ')), ['Files', 'Firefox']);
      expect(_names(index.match('browser')), ['Firefox']);
      expect(index.match('zzz'), isEmpty);
    });
  });

  group('LauncherSourceSearch', () {
    test('asks every source with the trimmed query', () async {
      final asked = <String>[];
      final search = LauncherSourceSearch();
      final hits = await search.search([
        _Source('a', (query) {
          asked.add(query);
          return [_result('one')];
        }),
        _Source('b', (query) async => [_result('two')]),
      ], '  calc ');
      expect(asked, ['calc']);
      expect(
        [for (final hit in hits!) hit.key],
        ['result:a:one', 'result:b:two'],
      );
    });

    test('a blank query asks nobody', () async {
      var asked = false;
      final hits = await LauncherSourceSearch().search([
        _Source('a', (_) {
          asked = true;
          return const [];
        }),
      ], '  ');
      expect(hits, isEmpty);
      expect(asked, isFalse);
    });

    test('a failing source hides nothing the others found', () async {
      final hits = await LauncherSourceSearch().search([
        _Source('bad', (_) => throw StateError('broken')),
        _Source('good', (_) => [_result('x')]),
      ], 'x');
      expect([for (final hit in hits!) hit.key], ['result:good:x']);
    });

    test('drops an answer that a later search overtook', () async {
      final slow = Completer<List<LauncherResult>>();
      final search = LauncherSourceSearch();
      final first = search.search([_Source('a', (_) => slow.future)], 'f');
      final second = search.search([
        _Source('a', (_) => [_result('fi')]),
      ], 'fi');
      slow.complete([_result('f')]);
      expect(await first, isNull);
      expect([for (final hit in (await second)!) hit.key], ['result:a:fi']);
    });

    test('cancel drops the search in flight', () async {
      final search = LauncherSourceSearch();
      final pending = search.search([
        _Source('a', (_) => [_result('x')]),
      ], 'x');
      search.cancel();
      expect(await pending, isNull);
    });
  });
}

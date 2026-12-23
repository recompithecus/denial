import 'dart:async';

import 'package:denial_flutter_sdk/launcher.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

LauncherApplication _app(
  String name, [
  String more = '',
  String description = '',
]) => LauncherApplication(
  id: name,
  name: name,
  searchableText: '$name $more'.toLowerCase(),
  description: description,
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

    // Sorted by name, as the launchers give it.
    final catalog = [
      _app('Alacritty', 'terminal emulator'),
      _app('Calculator', 'math'),
      _app('Files', 'folder manager'),
      _app('Firefox', 'web browser internet'),
      _app('GNOME Text Editor', 'org.gnome.texteditor notepad'),
      _app('LibreOffice Writer', 'word processor'),
      _app('Profile', 'account'),
      _app('Terminal', 'shell command line'),
      _app('Text Editor', 'plain text'),
    ];
    final index = LauncherSearchIndex(catalog);

    test('a name that starts with the query comes first', () {
      expect(_names(index.match('te')), [
        'Terminal',
        'Text Editor',
        'GNOME Text Editor',
        'LibreOffice Writer',
        'Alacritty',
        'Firefox',
      ]);
    });

    test('each word may start a word of the name', () {
      expect(_names(index.match('te ed')), [
        'GNOME Text Editor',
        'Text Editor',
      ]);
      expect(_names(index.match('office')), ['LibreOffice Writer']);
      expect(_names(index.match('writer libre')), ['LibreOffice Writer']);
    });

    test('the inside of a name comes before the other fields', () {
      expect(_names(index.match('fil')), ['Files', 'Profile']);
      expect(_names(index.match('ofil')), ['Profile']);
    });

    test('keywords and generic names find an app by what it does', () {
      expect(_names(index.match('browser')), ['Firefox']);
      expect(_names(index.match('word proc')), ['LibreOffice Writer']);
      expect(_names(index.match('terminal')), ['Terminal', 'Alacritty']);
    });

    test('every word must match somewhere', () {
      expect(index.match('web calculator'), isEmpty);
    });

    test('a description comes after everything else', () {
      final described = LauncherSearchIndex([
        _app('Epiphany', 'network', 'Web Browser\nBrowse the web'),
        _app('Firefox', 'web browser'),
        _app('Webcam', 'video'),
      ]);
      expect(_names(described.match('web')), ['Webcam', 'Firefox', 'Epiphany']);
      expect(_names(described.match('BROWSER')), ['Firefox', 'Epiphany']);
      // Its words may be in either.
      expect(_names(described.match('network web')), ['Epiphany']);
    });

    test('runs of space count as one', () {
      expect(_names(index.match('text   ed')), _names(index.match('text ed')));
    });

    test('finds everything the old substring search found', () {
      for (final query in ['e', 'ed', 'or', 'r w', 'note', 'gnome']) {
        final old = catalog.where((app) => app.searchableText.contains(query));
        expect(index.match(query), containsAll(old), reason: query);
      }
    });

    test('two hundred apps, a query per keystroke, stays cheap', () {
      final many = [
        for (var i = 0; i < 200; i += 1)
          _app('App number $i', 'keyword$i generic tool'),
      ];
      final big = LauncherSearchIndex(many);
      final watch = Stopwatch()..start();
      for (final query in ['a', 'ap', 'app', 'app n', 'app nu', 'tool 19']) {
        big.match(query);
      }
      watch.stop();
      // Six keystrokes; a frame is 16 ms. Generous for a loaded test host.
      expect(watch.elapsedMilliseconds, lessThan(16));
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

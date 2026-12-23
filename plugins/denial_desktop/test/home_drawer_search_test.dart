import 'dart:async';

import 'package:denial_desktop/src/launcher/home_drawer_search.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/launcher.dart';
import 'package:flutter/widgets.dart';
import 'package:test/test.dart';

DesktopApp _app(
  String name, {
  String? description,
  List<String> categories = const [],
  List<String> keywords = const [],
}) => DesktopApp(
  id: '${name.toLowerCase().replaceAll(' ', '-')}.desktop',
  name: name,
  exec: name,
  desktopPath: '/usr/share/applications/$name.desktop',
  categories: categories,
  keywords: keywords,
  description: description,
);

class _Source implements ShellLauncherSource {
  _Source(this.answer);

  final FutureOr<List<LauncherResult>> Function(String query) answer;

  @override
  String get id => 'test.source';

  @override
  FutureOr<List<LauncherResult>> search(String query) => answer(query);
}

LauncherResult _result(String name) => LauncherResult(
  id: name,
  name: name,
  buildIcon: (_) => const SizedBox(),
  onActivate: () {},
);

void main() {
  // In name order, as the drawer gives them.
  final catalog = [
    _app('Calculator'),
    _app('Files', keywords: ['folder']),
    _app('Firefox', description: 'Web Browser\nBrowse the World Wide Web'),
    _app('LibreOffice Writer', categories: ['Office']),
    _app('Terminal'),
    _app('Text Editor', description: 'Notepad'),
  ];
  final drawer = [
    for (final app in catalog)
      DrawerApp(
        item: HomeGridItem.app(app),
        name: app.name.toLowerCase(),
        entry: LauncherSearchEntry(
          name: app.name,
          searchableText: app.searchableText,
          description: app.description ?? '',
        ),
      ),
  ];
  final desk = LauncherSearchIndex([
    for (final app in catalog)
      LauncherApplication(
        id: app.id,
        name: app.name,
        searchableText: app.searchableText,
        description: app.description ?? '',
      ),
  ]);

  List<String> found(String query) => [
    for (final item in searchDrawerApps(drawer, query)) item.app!.name,
  ];

  test('with nothing typed it shows every app, in name order', () {
    expect(found('  '), [for (final app in catalog) app.name]);
  });

  test('typing narrows the apps, best match first', () {
    expect(found('te'), ['Terminal', 'Text Editor', 'LibreOffice Writer']);
    expect(found('fi'), ['Files', 'Firefox', 'LibreOffice Writer']);
    expect(found('zzz'), isEmpty);
  });

  test('each word must match, at a word of the name first', () {
    expect(found('te ed'), ['Text Editor']);
    expect(found('writer libre'), ['LibreOffice Writer']);
    expect(found('te firefox'), isEmpty);
  });

  test('finds an app by its description and keywords', () {
    expect(found('browser'), ['Firefox']);
    expect(found('notepad'), ['Text Editor']);
    expect(found('folder'), ['Files']);
  });

  test('finds what the desktop launcher finds, in the same order', () {
    for (final query in [
      ...['f', 'fi', 'te', 'te ed', 'office', 'e', 'r', 'web', 'desktop'],
      ...['LIBRE', ' text  editor ', 'folder', 'note', 'zzz'],
    ]) {
      expect(
        found(query),
        [for (final app in desk.match(query)) app.name],
        reason: query,
      );
    }
  });

  group('HomeDrawerSearch', () {
    final hidden = [
      for (final name in ['Welcome', 'Firefox'])
        DrawerApp(
          item: HomeGridItem.app(_app(name)),
          name: name.toLowerCase(),
          entry: LauncherSearchEntry(name: name, searchableText: name),
        ),
    ];
    List<String> names(HomeDrawerSearch search) => [
      for (final item in search.apps) item.app!.name,
    ];

    late HomeDrawerSearch search;
    setUp(() => search = HomeDrawerSearch()..index(drawer, hidden: hidden));
    tearDown(() => search.dispose());

    test('hidden apps come after all others, and only in a search', () {
      expect(names(search), isNot(contains('Welcome')));
      search.controller.text = 'e';
      expect(names(search).last, 'Welcome');
      expect(search.isHidden(search.apps.last), isTrue);
      // One the drawer lists too is not hidden.
      expect(names(search).where((name) => name == 'Firefox'), hasLength(1));
      expect(search.isHidden(search.apps.first), isFalse);
    });

    test('tells its listeners at every new query', () {
      var told = 0;
      search.addListener(() => told++);
      search.controller.text = 'f';
      search.controller.text = 'fi';
      search.controller.text = 'fi ';
      expect(told, 2);
    });

    test('adds what the launcher sources find, after the apps', () async {
      search.sources = [
        _Source((query) => [_result('$query in notes')]),
      ];
      search.controller.text = 'fire';
      expect(search.hits, isEmpty);
      await pumpEventQueue();
      expect(
        [for (final hit in search.hits) hit.result.name],
        ['fire in notes'],
      );
      expect(names(search), ['Firefox']);
    });

    test('an answer to an older query never shows', () async {
      final slow = Completer<List<LauncherResult>>();
      search.sources = [
        _Source((query) => query == 'f' ? slow.future : [_result(query)]),
      ];
      search.controller.text = 'f';
      search.controller.text = 'fi';
      await pumpEventQueue();
      slow.complete([_result('old')]);
      await pumpEventQueue();
      expect([for (final hit in search.hits) hit.result.name], ['fi']);
    });

    test('reset drops a search still in flight', () async {
      final slow = Completer<List<LauncherResult>>();
      search.sources = [_Source((_) => slow.future)];
      search.controller.text = 'fi';
      search.reset();
      slow.complete([_result('late')]);
      await pumpEventQueue();
      expect(search.hits, isEmpty);
      expect(search.active, isFalse);
      expect(names(search), [for (final app in catalog) app.name]);
    });

    test('a new catalog is searched at once', () {
      search.controller.text = 'cal';
      search.index(drawer.sublist(1), hidden: hidden);
      expect(names(search), isEmpty);
      search.index(drawer, hidden: hidden);
      expect(names(search), ['Calculator']);
    });
  });
}

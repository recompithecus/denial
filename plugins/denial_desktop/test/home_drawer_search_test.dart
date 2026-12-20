import 'dart:async';

import 'package:denial_desktop/src/launcher/home_drawer_search.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/launcher.dart';
import 'package:flutter/widgets.dart';
import 'package:test/test.dart';

HomeGridItem _app(
  String name, {
  String? generic,
  List<String> keywords = const [],
}) => HomeGridItem.app(
  DesktopApp(
    id: '${name.toLowerCase().replaceAll(' ', '-')}.desktop',
    name: name,
    exec: name,
    desktopPath: '/usr/share/applications/$name.desktop',
    categories: const [],
    keywords: keywords,
    genericName: generic,
  ),
);

LauncherApplication _describe(HomeGridItem app) => LauncherApplication(
  id: app.id,
  name: app.app!.name,
  searchableText: app.app!.searchableText,
);

List<String> _names(List<HomeGridItem> apps) => [
  for (final app in apps) app.app!.name,
];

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
    _app('Firefox', generic: 'Web Browser'),
    _app('Terminal'),
    _app('Text Editor', generic: 'Notepad'),
  ];

  late HomeDrawerSearch search;
  setUp(() => search = HomeDrawerSearch()..index(catalog, _describe));
  tearDown(() => search.dispose());

  test('with nothing typed it shows every app, in name order', () {
    expect(search.active, isFalse);
    expect(search.apps, same(catalog));
  });

  test('typing narrows the apps, best match first', () {
    search.controller.text = 'te';
    expect(search.active, isTrue);
    expect(_names(search.apps), ['Terminal', 'Text Editor']);
    search.controller.text = 'te ed';
    expect(_names(search.apps), ['Text Editor']);
  });

  test('finds an app by its generic name and keywords', () {
    search.controller.text = 'browser';
    expect(_names(search.apps), ['Firefox']);
    search.controller.text = 'notepad';
    expect(_names(search.apps), ['Text Editor']);
    search.controller.text = 'folder';
    expect(_names(search.apps), ['Files']);
  });

  test('tells its listeners at every keystroke', () {
    var told = 0;
    search.addListener(() => told++);
    search.controller.text = 'f';
    search.controller.text = 'fi';
    expect(told, 2);
  });

  test('nothing found is an empty list', () {
    search.controller.text = 'zzz';
    expect(search.apps, isEmpty);
  });

  test('adds what the launcher sources find, after the apps', () async {
    search.sources = [
      _Source((query) => [_result('$query in notes')]),
    ];
    search.controller.text = 'fi';
    expect(search.hits, isEmpty);
    await pumpEventQueue();
    expect([for (final hit in search.hits) hit.result.name], ['fi in notes']);
    expect(_names(search.apps), ['Files', 'Firefox']);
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

  test('clear empties the field and shows every app again', () {
    search.controller.text = 'fi';
    search.clear();
    expect(search.controller.text, isEmpty);
    expect(search.apps, same(catalog));
    expect(search.hits, isEmpty);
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
  });

  test('a new catalog is searched at once', () {
    search.controller.text = 'cal';
    final more = [...catalog, _app('Calendar')]
      ..sort((a, b) => a.app!.name.compareTo(b.app!.name));
    search.index(more, _describe);
    expect(_names(search.apps), ['Calculator', 'Calendar']);
  });
}

import 'package:denial_desktop/src/launcher/home_drawer_search.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/launcher.dart';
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
}

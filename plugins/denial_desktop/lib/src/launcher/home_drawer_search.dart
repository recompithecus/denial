import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/launcher.dart';

import 'widgets/home_app_tile.dart';

/// An app of the drawer with what a search reads of it.
@immutable
class DrawerApp {
  const DrawerApp({
    required this.item,
    required this.name,
    required this.entry,
  });

  factory DrawerApp.of(BuildContext context, HomeGridItem item) {
    final desktop = item.app;
    final name = HomeAppTile.nameOf(context, item);
    return DrawerApp(
      item: item,
      name: name.toLowerCase(),
      entry: LauncherSearchEntry(
        name: name,
        searchableText:
            desktop?.searchableText ??
            item.localApp?.searchableTextFor(context) ??
            '',
        description: desktop?.description ?? '',
      ),
    );
  }

  final HomeGridItem item;

  /// In lowercase: the drawer's order.
  final String name;

  /// What a search reads, as the desktop launcher reads it.
  final LauncherSearchEntry entry;
}

/// What [query] finds in [apps], best first: the same apps in the same order
/// as the desktop launcher finds ([LauncherSearchIndex]). An empty query
/// finds them all.
List<HomeGridItem> searchDrawerApps(List<DrawerApp> apps, String query) => [
  for (final app in matchLauncherSearch(apps, (app) => app.entry, query))
    app.item,
];

/// The app drawer's search: what is typed, and what it finds among the
/// drawer's apps ([searchDrawerApps]), among those the user hid, and from the
/// launcher sources. While nothing is typed, [apps] is the whole drawer.
class HomeDrawerSearch extends ChangeNotifier {
  HomeDrawerSearch() {
    controller.addListener(_typed);
  }

  final controller = TextEditingController();
  final focus = FocusNode(debugLabel: 'app drawer search');

  /// The plugins that add results to a launcher's search.
  Iterable<ShellLauncherSource> sources = const [];

  final _sourceSearch = LauncherSourceSearch();
  List<DrawerApp> _catalog = const [];
  List<DrawerApp> _hidden = const [];
  Set<String> _hiddenIds = const {};
  String _query = '';
  List<HomeGridItem> _apps = const [];
  List<LauncherSourceHit> _hits = const [];

  /// What is typed, trimmed and in lowercase.
  String get query => _query;

  /// Something is typed.
  bool get active => _query.isNotEmpty;

  /// The apps that the query finds, best first, those the user hid after all
  /// others; the drawer's own in name order while nothing is typed.
  List<HomeGridItem> get apps => _apps;

  /// What the launcher sources found for the query. They answer after the
  /// apps, and an answer to an older query never shows.
  List<LauncherSourceHit> get hits => _hits;

  /// Whether [app] is one the user hid, which only a search shows.
  bool isHidden(HomeGridItem app) => _hiddenIds.contains(app.id);

  /// Searches [catalog], the drawer's apps in name order, and [hidden], the
  /// apps the user hid, from now on: a search finds those too, Enter never
  /// prefers them, and the list without a search never shows them. Cheap
  /// while both are the same lists as last time.
  void index(List<DrawerApp> catalog, {List<DrawerApp> hidden = const []}) {
    if (identical(catalog, _catalog) && identical(hidden, _hidden)) return;
    _catalog = catalog;
    _hidden = hidden;
    final shown = {for (final app in catalog) app.item.id};
    _hiddenIds = {
      for (final app in hidden)
        if (!shown.contains(app.item.id)) app.item.id,
    };
    _apps = _match();
  }

  List<HomeGridItem> _match() => [
    ...searchDrawerApps(_catalog, _query),
    if (active) ...searchDrawerApps(_hidden, _query).where(isHidden),
  ];

  void _typed() {
    final query = controller.text.trim().toLowerCase();
    if (query == _query) return;
    _query = query;
    _apps = _match();
    _hits = const [];
    notifyListeners();
    unawaited(_askSources(query));
  }

  Future<void> _askSources(String query) async {
    final hits = await _sourceSearch.search(sources, query);
    if (hits == null || hits.isEmpty || query != _query) return;
    _hits = hits;
    notifyListeners();
  }

  /// Empties the field and keeps the keyboard.
  void clear() => controller.clear();

  /// Empties the field as the drawer closes.
  void reset() {
    _sourceSearch.cancel();
    controller.clear();
  }

  @override
  void dispose() {
    _sourceSearch.cancel();
    controller
      ..removeListener(_typed)
      ..dispose();
    focus.dispose();
    super.dispose();
  }
}

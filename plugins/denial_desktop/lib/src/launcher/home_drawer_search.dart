import 'dart:async';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/launcher.dart';
import 'package:flutter/widgets.dart';

import 'widgets/home_app_tile.dart';

/// The app drawer's search: what is typed, and what it finds among the
/// drawer's apps and from the launcher sources.
///
/// Apps match through the SDK's [LauncherSearchIndex], the same one the
/// desk launcher uses. While nothing is typed, [apps] is the whole drawer.
class HomeDrawerSearch extends ChangeNotifier {
  HomeDrawerSearch() {
    controller.addListener(_typed);
  }

  final controller = TextEditingController();
  final focus = FocusNode(debugLabel: 'home-drawer-search');

  /// The plugins that add results to a launcher's search.
  Iterable<ShellLauncherSource> sources = const [];

  final _sourceSearch = LauncherSourceSearch();
  List<HomeGridItem>? _catalog;
  List<HomeGridItem> _hidden = const [];
  LauncherSearchIndex _hiddenIndex = LauncherSearchIndex(const []);
  Set<String> _hiddenIds = const {};
  LauncherSearchIndex _index = LauncherSearchIndex(const []);
  Map<String, HomeGridItem> _byId = const {};
  String _query = '';
  List<HomeGridItem> _apps = const [];
  List<LauncherSourceHit> _hits = const [];

  /// Something is typed.
  bool get active => _query.trim().isNotEmpty;

  /// The drawer's apps that the query finds, best first; all of them in
  /// name order while nothing is typed.
  List<HomeGridItem> get apps => _apps;

  /// What the launcher sources found for the query. They answer after the
  /// apps, and an answer to an older query never shows.
  List<LauncherSourceHit> get hits => _hits;

  /// Whether [app] is one the user hid, which only a search shows.
  bool isHidden(HomeGridItem app) => _hiddenIds.contains(app.id);

  /// Searches [hidden], the apps the user hid, too, after every app the
  /// drawer shows: a search finds them, Enter never prefers them, and the
  /// list without a search never shows them.
  void indexHidden(
    List<HomeGridItem> hidden,
    LauncherApplication Function(HomeGridItem app) describe,
  ) {
    if (identical(hidden, _hidden)) return;
    _hidden = hidden;
    _hiddenIds = {for (final app in hidden) app.id};
    _hiddenIndex = LauncherSearchIndex([
      for (final app in hidden) describe(app),
    ]);
    _apps = _match();
    if (active) notifyListeners();
  }

  /// Searches [catalog], the drawer's apps in name order, from now on, as
  /// [describe] names them. Cheap when it is the same list as last time: a
  /// new locale comes as a new list.
  void index(
    List<HomeGridItem> catalog,
    LauncherApplication Function(HomeGridItem app) describe,
  ) {
    if (identical(catalog, _catalog)) return;
    _catalog = catalog;
    _byId = {for (final app in catalog) app.id: app};
    _index = LauncherSearchIndex([for (final app in catalog) describe(app)]);
    _apps = _match();
  }

  /// What the search knows of [app]: its name and searchable text.
  static LauncherApplication describe(BuildContext context, HomeGridItem app) {
    final name = HomeAppTile.nameOf(context, app);
    return LauncherApplication(
      id: app.id,
      name: name,
      searchableText:
          app.app?.searchableText ??
          app.localApp?.searchableTextFor(context) ??
          name.toLowerCase(),
    );
  }

  List<HomeGridItem> _match() {
    if (!active) return _catalog ?? const [];
    final hidden = {for (final app in _hidden) app.id: app};
    return [
      for (final found in _index.match(_query)) ?_byId[found.id],
      for (final found in _hiddenIndex.match(_query))
        if (!_byId.containsKey(found.id)) ?hidden[found.id],
    ];
  }

  void _typed() {
    if (controller.text == _query) return;
    _query = controller.text;
    _apps = _match();
    _hits = const [];
    notifyListeners();
    unawaited(_askSources(_query));
  }

  Future<void> _askSources(String query) async {
    final hits = await _sourceSearch.search(sources, query);
    if (hits == null || hits.isEmpty || query != _query) return;
    _hits = hits;
    notifyListeners();
  }

  /// Empties the field and keeps the keyboard.
  void clear() => controller.clear();

  /// Empties the field and lets go of the keyboard, as the drawer closes.
  void reset() {
    _sourceSearch.cancel();
    controller.clear();
    focus.unfocus();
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

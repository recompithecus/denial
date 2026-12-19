import '../models/home_grid_item.dart';
import 'home_grid_layout.dart';

/// Home's grid and the application catalog beside it. Home holds what the
/// user placed on it; [apps] holds every application that can launch,
/// whether or not home shows it.
class HomeGridState {
  /// A state built from [slots] alone has the apps on them as its catalog.
  HomeGridState({
    required List<HomeGridItem?> slots,
    List<HomeGridItem>? catalog,
    this.page = 0,
    this.pages = 0,
    this.drawer = false,
    this.sharedBottomRow = false,
    this.addNewApps = true,
  }) : slots = List.unmodifiable(slots),
       apps = List.unmodifiable(catalog ?? HomeGridLayout.appsIn(slots));

  HomeGridState._({
    required this.slots,
    required this.apps,
    required this.page,
    required this.pages,
    required this.drawer,
    required this.sharedBottomRow,
    required this.addNewApps,
  });

  final List<HomeGridItem?> slots;
  final int page;

  /// Pages the user made in the shown orientation; home shows more when its
  /// items need them ([HomeGridLayout.pageCount]).
  final int pages;

  /// A swipe up on home opens every app in a drawer.
  final bool drawer;

  /// The first page's bottom row shows on every page.
  final bool sharedBottomRow;

  /// Apps installed later go on home by themselves.
  final bool addNewApps;

  /// Every application that can launch, on home or not: the catalog the
  /// drawer, the launcher and window labels read.
  final List<HomeGridItem> apps;

  /// The applications on home, folder contents included.
  Iterable<HomeGridItem> get appsOnHome => HomeGridLayout.appsIn(slots);

  /// Whether home holds the app, folder or widget with [id], in a folder or
  /// not.
  bool holds(String id) => slots.any(
    (item) =>
        item != null && (item.id == id || item.apps.any((app) => app.id == id)),
  );

  /// The catalog's apps that home does not show.
  Iterable<HomeGridItem> get appsOffHome {
    final onHome = {for (final app in appsOnHome) app.id};
    return apps.where((app) => !onHome.contains(app.id));
  }

  /// Every app can be opened from the phone: the drawer shows the catalog,
  /// or home holds every app and will hold each new one. Home never has to
  /// hold an app while the drawer is on.
  bool get everyAppReachable => drawer || (addNewApps && appsOffHome.isEmpty);

  HomeGridState copyWith({
    List<HomeGridItem?>? slots,
    List<HomeGridItem>? catalog,
    int? page,
    int? pages,
    bool? drawer,
    bool? sharedBottomRow,
    bool? addNewApps,
  }) {
    return HomeGridState._(
      slots: slots == null ? this.slots : List.unmodifiable(slots),
      apps: catalog == null ? apps : List.unmodifiable(catalog),
      page: page ?? this.page,
      pages: pages ?? this.pages,
      drawer: drawer ?? this.drawer,
      sharedBottomRow: sharedBottomRow ?? this.sharedBottomRow,
      addNewApps: addNewApps ?? this.addNewApps,
    );
  }
}

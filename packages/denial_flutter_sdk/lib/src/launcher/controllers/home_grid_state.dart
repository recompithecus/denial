import '../models/home_grid_item.dart';
import 'home_grid_layout.dart';

class HomeGridState {
  HomeGridState({
    required List<HomeGridItem?> slots,
    this.page = 0,
    this.pages = 0,
    this.drawer = false,
    this.sharedBottomRow = false,
  }) : slots = List.unmodifiable(slots);

  HomeGridState._({
    required this.slots,
    required this.page,
    required this.pages,
    required this.drawer,
    required this.sharedBottomRow,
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

  /// Every application on the grid, folder contents included.
  Iterable<HomeGridItem> get apps => HomeGridLayout.appsIn(slots);

  HomeGridState copyWith({
    List<HomeGridItem?>? slots,
    int? page,
    int? pages,
    bool? drawer,
    bool? sharedBottomRow,
  }) {
    return HomeGridState._(
      slots: slots == null ? this.slots : List.unmodifiable(slots),
      page: page ?? this.page,
      pages: pages ?? this.pages,
      drawer: drawer ?? this.drawer,
      sharedBottomRow: sharedBottomRow ?? this.sharedBottomRow,
    );
  }
}

import '../models/home_grid_item.dart';

/// Every orientation's saved layout of home. All of them hold the same
/// items, each in its own arrangement: the one place that changes which
/// items a layout holds, so a change in one orientation reaches the others.
class HomeOrientationLayouts {
  HomeOrientationLayouts([
    Map<HomeOrientation, List<HomeLayoutSlot?>> layouts = const {},
  ]) : _layouts = {...layouts};

  final Map<HomeOrientation, List<HomeLayoutSlot?>> _layouts;

  /// Each orientation's layout, for saving.
  Map<HomeOrientation, List<HomeLayoutSlot?>> get all => {..._layouts};

  /// [orientation]'s layout; null when home has none for it yet.
  List<HomeLayoutSlot?>? operator [](HomeOrientation orientation) =>
      _layouts[orientation];

  /// Makes [layout] [orientation]'s layout, and brings each other saved
  /// layout to the same items ([syncLayout]).
  void update(HomeOrientation orientation, List<HomeLayoutSlot?> layout) {
    _layouts[orientation] = layout;
    final ids = idsIn(layout);
    for (final other in HomeOrientation.values) {
      if (other == orientation) continue;
      if (_layouts[other] case final saved?) {
        _layouts[other] = syncLayout(saved, ids);
      }
    }
  }

  /// The apps and widgets [layout] holds, folders' apps included.
  static Set<String> idsIn(List<HomeLayoutSlot?> layout) => {
    for (final slot in layout)
      if (slot != null) ...(slot.children ?? [slot.id]),
  };

  /// [layout], another orientation's saved slots, holding the items in
  /// [ids] and only those: an item not in it leaves, and an item it lacks
  /// goes after its last slot. Both orientations then hold the same items,
  /// each in its own arrangement. [layout] itself when nothing changes.
  static List<HomeLayoutSlot?> syncLayout(
    List<HomeLayoutSlot?> layout,
    Set<String> ids,
  ) {
    final kept = <String>{};
    var changed = false;
    final next = <HomeLayoutSlot?>[];
    for (final slot in layout) {
      if (slot == null) {
        next.add(null);
        continue;
      }
      final children = slot.children;
      if (children == null) {
        if (ids.contains(slot.id) && kept.add(slot.id)) {
          next.add(slot);
        } else {
          changed = true;
          next.add(null);
        }
        continue;
      }
      final left = [
        for (final id in children)
          if (ids.contains(id) && kept.add(id)) id,
      ];
      if (left.length == children.length) {
        next.add(slot);
        continue;
      }
      changed = true;
      next.add(
        left.isEmpty
            ? null
            : HomeLayoutSlot(id: slot.id, name: slot.name, children: left),
      );
    }
    for (final id in ids) {
      if (kept.contains(id)) continue;
      changed = true;
      next.add(HomeLayoutSlot(id: id));
    }
    return changed ? next : layout;
  }
}

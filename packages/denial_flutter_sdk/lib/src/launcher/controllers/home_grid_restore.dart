import '../../local_apps/local_flutter_application.dart';
import '../models/desktop_app.dart';
import '../models/home_grid_item.dart';
import 'home_grid_layout.dart';

/// Home's slots from a saved layout and the application catalog.
///
/// Home holds what the user placed on it: apps, folders and widgets. The
/// catalog holds every application that can launch; the drawer and the
/// launcher's search show it. Nothing here puts a catalog app on home unless
/// the caller asks for it: [restoreSlots] with `placeMissing`, and
/// [placeNewApps] with `add`.
abstract final class HomeGridRestore {
  /// Every application that can launch, by grid id, in catalog order.
  static Map<String, HomeGridItem> catalogItems(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
  ) {
    return <String, HomeGridItem>{
      for (final app in apps) 'app:${app.id}': HomeGridItem.app(app),
      for (final app in localApps)
        'local:${app.id}': HomeGridItem.localApp(app),
    };
  }

  /// The apps and widgets on home, by id, folders' apps included: what
  /// another orientation's layout holds, since both hold the same items.
  static Map<String, HomeGridItem> itemsOn(List<HomeGridItem?> slots) {
    return <String, HomeGridItem>{
      for (final item in slots)
        if (item != null)
          if (item.isFolder)
            for (final app in item.folderApps) app.id: app
          else
            item.id: item,
    };
  }

  /// [saved] laid out with the items of [members]: an app or widget it has
  /// no more leaves home, and a folder keeps the apps it still has. With
  /// [placeMissing], each member the layout lacks follows it: the clock in
  /// the first free cell, apps after the saved slots. Without it, home holds
  /// what the layout holds and nothing else.
  static List<HomeGridItem?> restoreSlots(
    List<HomeLayoutSlot?>? saved,
    Map<String, HomeGridItem> members, {
    bool placeMissing = false,
  }) {
    final used = <String>{};
    var slots = <HomeGridItem?>[];

    for (var index = 0; index < (saved?.length ?? 0); index += 1) {
      final slot = saved![index];
      if (slot == null || used.contains(slot.id)) {
        continue;
      }
      final HomeGridItem? item;
      if (slot.id.startsWith(HomeGridItem.folderIdPrefix)) {
        item = HomeGridLayout.folderOrSingleApp(slot.id, slot.name ?? '', [
          for (final id in {...?slot.children})
            if (!used.contains(id)) ?members[id],
        ]);
      } else {
        final member = members[slot.id];
        item = member?.resize(
          colSpan: slot.colSpan ?? member.colSpan,
          rowSpan: slot.rowSpan ?? member.rowSpan,
        );
      }
      if (item == null) {
        continue;
      }

      final placed = HomeGridLayout.placeItemAt(slots, index, item);
      // A cell the bottom row's rules or another item take: the next free
      // one, so a folder keeps its apps.
      slots = identical(placed, slots)
          ? HomeGridLayout.placeItemAfter(slots, index, item)
          : placed;
      used
        ..add(item.id)
        ..addAll(item.apps.map((app) => app.id));
    }

    if (!placeMissing) {
      return slots;
    }
    if (members[HomeGridItem.clockId] case final clock?
        when !used.contains(clock.id)) {
      slots = HomeGridLayout.placeItemInFirstFreeSlot(slots, clock);
    }
    for (final item in members.values) {
      if (item.id == HomeGridItem.clockId || used.contains(item.id)) {
        continue;
      }
      slots = HomeGridLayout.placeItemAfter(slots, saved?.length ?? 0, item);
    }
    return slots;
  }

  /// [currentSlots] with the [catalog]'s current apps: an app it no longer
  /// has leaves home and its folder, and a changed app is updated. A refresh
  /// never adds an app to home; [placeNewApps] decides that.
  static List<HomeGridItem?> refreshSlots(
    List<HomeGridItem?> currentSlots,
    Map<String, HomeGridItem> catalog,
  ) {
    final placedIds = <String>{};
    var next = <HomeGridItem?>[];

    for (var index = 0; index < currentSlots.length; index += 1) {
      final current = currentSlots[index];
      if (current == null || placedIds.contains(current.id)) {
        continue;
      }

      final item = switch (current.type) {
        HomeGridItemType.clock => current,
        HomeGridItemType.app => catalog[current.id],
        HomeGridItemType.folder => HomeGridLayout.folderOrSingleApp(
          current.id,
          current.folderName!,
          [
            for (final app in current.folderApps)
              if (!placedIds.contains(app.id)) ?catalog[app.id],
          ],
        ),
      };
      if (item == null) {
        continue;
      }

      final placed = HomeGridLayout.placeItemAt(next, index, item);
      next = identical(placed, next)
          ? HomeGridLayout.placeItemInFirstFreeSlot(next, item)
          : placed;
      placedIds
        ..add(item.id)
        ..addAll(item.apps.map((app) => app.id));
    }
    return next;
  }

  /// Marks every [catalog] app as seen by home. With [add], each app home
  /// had not seen yet goes after the last slot; an app home has seen, and
  /// the user took off, stays off.
  static ({List<HomeGridItem?> slots, Set<String> seen}) placeNewApps(
    List<HomeGridItem?> slots,
    Map<String, HomeGridItem> catalog,
    Set<String> seen, {
    required bool add,
  }) {
    final onHome = itemsOn(slots);
    final nextSeen = {...seen};
    var next = slots;
    for (final MapEntry(key: id, value: item) in catalog.entries) {
      if (!nextSeen.add(id) || !add || onHome.containsKey(id)) continue;
      next = HomeGridLayout.placeItemAfter(next, next.length, item);
    }
    return (slots: next, seen: nextSeen);
  }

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

import '../../local_apps/local_flutter_application.dart';
import '../models/desktop_app.dart';
import '../models/home_grid_item.dart';
import 'home_grid_layout.dart';

/// Home's slots from a saved layout and the installed applications.
abstract final class HomeGridRestore {
  static List<HomeGridItem?> initialSlotsForApps(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
    List<HomeLayoutSlot?>? savedLayout,
  ) {
    final appsById = _appItemsById(apps, localApps);
    final clock = HomeGridItem.clock();
    final used = <String>{};
    var slots = <HomeGridItem?>[];

    for (var index = 0; index < (savedLayout?.length ?? 0); index += 1) {
      final slot = savedLayout![index];
      if (slot == null || used.contains(slot.id)) {
        continue;
      }
      final HomeGridItem? item;
      if (slot.id == HomeGridItem.clockId) {
        item = clock.resize(
          colSpan: slot.colSpan ?? clock.colSpan,
          rowSpan: slot.rowSpan ?? clock.rowSpan,
        );
      } else if (slot.id.startsWith(HomeGridItem.folderIdPrefix)) {
        item = HomeGridLayout.folderOrSingleApp(slot.id, slot.name ?? '', [
          for (final id in {...?slot.children})
            if (!used.contains(id)) ?appsById[id],
        ]);
      } else {
        item = appsById[slot.id];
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

    if (!used.contains(clock.id)) {
      slots = HomeGridLayout.placeItemInFirstFreeSlot(slots, clock);
    }
    for (final item in appsById.values) {
      if (used.contains(item.id)) {
        continue;
      }
      slots = HomeGridLayout.placeItemAfter(
        slots,
        savedLayout?.length ?? 0,
        item,
      );
    }
    return slots;
  }

  static List<HomeGridItem?> refreshSlotsForApps(
    List<HomeGridItem?> currentSlots,
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
  ) {
    final appsById = _appItemsById(apps, localApps);
    final placedIds = <String>{};
    var next = <HomeGridItem?>[];

    for (var index = 0; index < currentSlots.length; index += 1) {
      final current = currentSlots[index];
      if (current == null || placedIds.contains(current.id)) {
        continue;
      }

      final item = switch (current.type) {
        HomeGridItemType.clock => current,
        HomeGridItemType.app => appsById[current.id],
        HomeGridItemType.folder => HomeGridLayout.folderOrSingleApp(
          current.id,
          current.folderName!,
          [
            for (final app in current.folderApps)
              if (!placedIds.contains(app.id)) ?appsById[app.id],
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

    for (final item in appsById.values) {
      if (placedIds.contains(item.id)) {
        continue;
      }
      next = HomeGridLayout.placeItemAfter(next, currentSlots.length, item);
      placedIds.add(item.id);
    }
    return next;
  }

  static Map<String, HomeGridItem> _appItemsById(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
  ) {
    return <String, HomeGridItem>{
      for (final app in apps) 'app:${app.id}': HomeGridItem.app(app),
      for (final app in localApps)
        'local:${app.id}': HomeGridItem.localApp(app),
    };
  }
}

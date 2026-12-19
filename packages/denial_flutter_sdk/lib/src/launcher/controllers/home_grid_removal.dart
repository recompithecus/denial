import 'package:flutter/foundation.dart';

import '../models/home_grid_item.dart';
import 'home_grid_layout.dart';

/// An item taken off home, and where it was: enough to put it back.
@immutable
class HomeRemoval {
  const HomeRemoval({
    required this.item,
    required this.index,
    this.folderId,
    this.folderName,
    this.folderPosition = 0,
    this.drawerTurnedOn = false,
  });

  final HomeGridItem item;

  /// The item's anchor, or its folder's.
  final int index;

  /// The folder the app was in, its name and the app's place in it.
  final String? folderId;
  final String? folderName;
  final int folderPosition;

  /// The drawer was off and came on, so the app stays reachable; putting
  /// the item back turns it off again.
  final bool drawerTurnedOn;

  HomeRemoval withDrawerTurnedOn() => HomeRemoval(
    item: item,
    index: index,
    folderId: folderId,
    folderName: folderName,
    folderPosition: folderPosition,
    drawerTurnedOn: true,
  );
}

/// Taking items off home and putting them back. An item off home stays in
/// the catalog: the drawer and the launcher's search still show it.
abstract final class HomeGridRemoval {
  /// [slots] without the item with [id]: an app, folder or widget on the
  /// grid, or an app in a folder. Null when home does not hold it.
  static ({List<HomeGridItem?> slots, HomeRemoval removal})? remove(
    List<HomeGridItem?> slots,
    String id,
  ) {
    for (var index = 0; index < slots.length; index += 1) {
      final item = slots[index];
      if (item == null) continue;
      if (item.id == id) {
        return (
          slots: [...slots]..[index] = null,
          removal: HomeRemoval(item: item, index: index),
        );
      }
      final position = item.folderApps.indexWhere((app) => app.id == id);
      if (position < 0) continue;
      final taken = HomeGridLayout.takeFromFolder(slots, index, id)!;
      return (
        slots: taken.slots,
        removal: HomeRemoval(
          item: taken.app,
          index: index,
          folderId: item.id,
          folderName: item.folderName,
          folderPosition: position,
        ),
      );
    }
    return null;
  }

  /// [slots] with [removal]'s item back: in its folder, the folder made
  /// again when it dissolved into one app, or in its cell, else the nearest
  /// free one on its page. Null when home holds the item again.
  static List<HomeGridItem?>? putBack(
    List<HomeGridItem?> slots,
    HomeRemoval removal,
    int pageSize,
  ) {
    final item = removal.item;
    final onHome = {
      for (final slot in slots)
        if (slot != null) ...[slot.id, ...slot.apps.map((app) => app.id)],
    };
    if (onHome.contains(item.id) ||
        item.apps.any((app) => onHome.contains(app.id))) {
      return null;
    }
    if (removal.folderId case final folderId?) {
      final back = _intoFolder(slots, removal, folderId);
      if (back != null) return back;
    }
    final placed = HomeGridLayout.placeItemAt(slots, removal.index, item);
    if (!identical(placed, slots)) return placed;
    if (item.colSpan == 1 && item.rowSpan == 1) {
      final cell = HomeGridLayout.freeCellNear(slots, removal.index, pageSize);
      return HomeGridLayout.ensureListLength([...slots], cell + 1)
        ..[cell] = item;
    }
    final pageStart = removal.index - removal.index % pageSize;
    return HomeGridLayout.placeItemAfter(slots, pageStart, item);
  }

  static List<HomeGridItem?>? _intoFolder(
    List<HomeGridItem?> slots,
    HomeRemoval removal,
    String folderId,
  ) {
    final at = slots.indexWhere((slot) => slot?.id == folderId);
    if (at >= 0) {
      final folder = slots[at]!;
      final apps = [...folder.folderApps];
      apps.insert(removal.folderPosition.clamp(0, apps.length), removal.item);
      return [...slots]..[at] = folder.withFolder(apps: apps);
    }
    // A folder left with one app became that app, in the folder's cell.
    final single = removal.index < slots.length ? slots[removal.index] : null;
    if (single == null || !single.isApp) return null;
    final apps = [single];
    apps.insert(removal.folderPosition.clamp(0, 1), removal.item);
    return [...slots]
      ..[removal.index] = HomeGridItem.folder(
        id: folderId,
        name: removal.folderName ?? '',
        apps: apps,
      );
  }
}

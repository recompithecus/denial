import 'package:flutter/foundation.dart';

import '../models/home_grid_item.dart';

/// Where an app or widget sat in one orientation's layout before it left
/// home.
@immutable
class HomeLayoutPlace {
  const HomeLayoutPlace({
    required this.slot,
    required this.index,
    this.folderId,
    this.folderName,
    this.folderPosition = 0,
  });

  /// The item's own saved slot, its size included.
  final HomeLayoutSlot slot;

  /// Its cell, or its folder's.
  final int index;

  /// The folder it was in, the folder's name and its place there.
  final String? folderId;
  final String? folderName;
  final int folderPosition;
}

/// Every orientation's saved layout of home. All of them hold the same
/// items, each in its own arrangement: the one place that changes which
/// items a layout holds, so a change in one orientation reaches the others.
///
/// An item that leaves home leaves every layout, and each remembers where
/// it was. One that comes back goes, in every orientation but the one that
/// placed it, where that orientation last had it, else in its first free
/// cell. Undo, Add to home and an app shown again follow that one rule.
class HomeOrientationLayouts {
  HomeOrientationLayouts([
    Map<HomeOrientation, List<HomeLayoutSlot?>> layouts = const {},
  ]) : _layouts = {...layouts};

  final Map<HomeOrientation, List<HomeLayoutSlot?>> _layouts;

  /// Where each orientation last had each item off home, by item id.
  final Map<HomeOrientation, Map<String, HomeLayoutPlace>> _places = {};

  /// Each orientation's layout, for saving.
  Map<HomeOrientation, List<HomeLayoutSlot?>> get all => {..._layouts};

  /// [orientation]'s layout; null when home has none for it yet.
  List<HomeLayoutSlot?>? operator [](HomeOrientation orientation) =>
      _layouts[orientation];

  /// Where [orientation] last had the app or widget [id], while it is off
  /// home; null when it is on home or that orientation never had it.
  HomeLayoutPlace? placeOf(HomeOrientation orientation, String id) =>
      _places[orientation]?[id];

  /// Makes [layout] [orientation]'s layout, and brings each other saved
  /// layout to the same items ([syncLayout]). Every layout remembers where
  /// it had each item that left it.
  void update(HomeOrientation orientation, List<HomeLayoutSlot?> layout) {
    _set(orientation, layout);
    final ids = idsIn(layout);
    for (final other in HomeOrientation.values) {
      if (other == orientation) continue;
      if (_layouts[other] case final saved?) {
        _set(other, syncLayout(saved, ids, _places[other] ?? const {}));
      }
    }
  }

  void _set(HomeOrientation orientation, List<HomeLayoutSlot?> layout) {
    final before = _layouts[orientation];
    _layouts[orientation] = layout;
    if (before == null || identical(before, layout)) return;
    final places = _places.putIfAbsent(orientation, () => {});
    final now = idsIn(layout);
    places.removeWhere((id, _) => now.contains(id));
    for (final MapEntry(key: id, value: place) in placesIn(before).entries) {
      if (!now.contains(id)) places[id] = place;
    }
  }

  /// The apps and widgets [layout] holds, folders' apps included.
  static Set<String> idsIn(List<HomeLayoutSlot?> layout) => {
    for (final slot in layout)
      if (slot != null) ...(slot.children ?? [slot.id]),
  };

  /// Where [layout] has each of its apps and widgets.
  static Map<String, HomeLayoutPlace> placesIn(List<HomeLayoutSlot?> layout) {
    final places = <String, HomeLayoutPlace>{};
    for (var index = 0; index < layout.length; index += 1) {
      final slot = layout[index];
      if (slot == null) continue;
      final children = slot.children;
      if (children == null) {
        places.putIfAbsent(
          slot.id,
          () => HomeLayoutPlace(slot: slot, index: index),
        );
        continue;
      }
      for (var position = 0; position < children.length; position += 1) {
        places.putIfAbsent(
          children[position],
          () => HomeLayoutPlace(
            slot: HomeLayoutSlot(id: children[position]),
            index: index,
            folderId: slot.id,
            folderName: slot.name,
            folderPosition: position,
          ),
        );
      }
    }
    return places;
  }

  /// [layout], another orientation's saved slots, holding the items in
  /// [ids] and only those. An item not in it leaves its cell or folder. An
  /// item it lacks goes back to its place in [places] (its folder, the
  /// folder made again, or its cell) when that is free, else in the first
  /// free cell. [layout] itself when nothing changes.
  static List<HomeLayoutSlot?> syncLayout(
    List<HomeLayoutSlot?> layout,
    Set<String> ids, [
    Map<String, HomeLayoutPlace> places = const {},
  ]) {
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
    final missing = [
      for (final id in ids)
        if (!kept.contains(id)) id,
    ];
    if (missing.isEmpty) return changed ? next : layout;
    _putBack(next, missing, places);
    return next;
  }

  /// Puts each of [ids] back into [layout]: a folder's apps together, in
  /// their order, then each other item in its own cell.
  static void _putBack(
    List<HomeLayoutSlot?> layout,
    List<String> ids,
    Map<String, HomeLayoutPlace> places,
  ) {
    final folders = <String, List<HomeLayoutPlace>>{};
    final singles = <String>[];
    for (final id in ids) {
      final place = places[id];
      if (place?.folderId case final folderId?) {
        folders.putIfAbsent(folderId, () => []).add(place!);
      } else {
        singles.add(id);
      }
    }
    for (final MapEntry(key: folderId, value: apps) in folders.entries) {
      apps.sort((a, b) => a.folderPosition.compareTo(b.folderPosition));
      if (!_intoFolder(layout, folderId, apps)) {
        singles.addAll(apps.map((app) => app.slot.id));
      }
    }
    for (final id in singles) {
      final place = places[id];
      final slot = place?.slot ?? HomeLayoutSlot(id: id);
      if (place != null &&
          place.folderId == null &&
          _free(layout, place.index)) {
        _placeAt(layout, place.index, slot);
      } else {
        _placeAt(layout, _firstFree(layout), slot);
      }
    }
  }

  /// Puts [apps], in their folder's order, back in the folder [folderId]:
  /// the folder where it still is; else made again in its cell, with the
  /// app it dissolved into when one holds the cell. False when the cell
  /// holds something else.
  static bool _intoFolder(
    List<HomeLayoutSlot?> layout,
    String folderId,
    List<HomeLayoutPlace> apps,
  ) {
    final at = layout.indexWhere((slot) => slot?.id == folderId);
    final index = at >= 0 ? at : apps.first.index;
    final current = index < layout.length ? layout[index] : null;
    final List<String> children;
    if (at >= 0) {
      children = [...?current!.children];
    } else if (current == null) {
      children = [];
    } else if (current.children == null && _isApp(current.id)) {
      // A folder left with one app became that app, in the folder's cell.
      children = [current.id];
    } else {
      return false;
    }
    for (final app in apps) {
      children.insert(
        app.folderPosition.clamp(0, children.length),
        app.slot.id,
      );
    }
    _placeAt(
      layout,
      index,
      HomeLayoutSlot(
        id: folderId,
        name: current?.name ?? apps.first.folderName,
        children: children,
      ),
    );
    return true;
  }

  static bool _isApp(String id) =>
      id.startsWith('app:') || id.startsWith('local:');

  static bool _free(List<HomeLayoutSlot?> layout, int index) =>
      index >= layout.length || layout[index] == null;

  static int _firstFree(List<HomeLayoutSlot?> layout) {
    final index = layout.indexOf(null);
    return index < 0 ? layout.length : index;
  }

  static void _placeAt(
    List<HomeLayoutSlot?> layout,
    int index,
    HomeLayoutSlot slot,
  ) {
    while (layout.length <= index) {
      layout.add(null);
    }
    layout[index] = slot;
  }
}

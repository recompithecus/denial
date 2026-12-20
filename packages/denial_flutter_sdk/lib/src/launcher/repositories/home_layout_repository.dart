import 'dart:convert';
import 'dart:io';

import '../runtime_paths.dart';
import '../models/home_grid_item.dart';

/// The saved home layouts.
class HomeSavedLayouts {
  const HomeSavedLayouts({
    this.layouts = const {},
    this.unassigned,
    this.pages = const {},
    this.drawer = false,
    this.sharedBottomRow = false,
    this.addNewApps = true,
    this.seen,
  });

  final Map<HomeOrientation, List<HomeLayoutSlot?>> layouts;

  /// Pages the user added in each orientation, empty ones included. Home
  /// shows at least as many pages as its items need.
  final Map<HomeOrientation, int> pages;

  /// A swipe up on home opens every app in a drawer.
  final bool drawer;

  /// The bottom row of the first page shows on every page; the other pages
  /// leave their bottom row free.
  final bool sharedBottomRow;

  /// Apps home had not seen yet go on it, after its last item.
  final bool addNewApps;

  /// Every app home has seen, so an app the user took off home stays off:
  /// only an app not in it is new. Null in files from before home kept it
  /// (version 5 and older), where home held every app.
  final Set<String>? seen;

  /// A layout not yet shown in any orientation, as in files from before
  /// orientations: it belongs to whichever orientation home shows first.
  final List<HomeLayoutSlot?>? unassigned;
}

class HomeLayoutRepository {
  const HomeLayoutRepository({required this._paths});

  final RuntimePaths _paths;

  Future<HomeSavedLayouts> readSavedLayouts() async {
    try {
      final file = await _paths.layoutFile();
      if (!await file.exists()) {
        return const HomeSavedLayouts();
      }

      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, Object?>) {
        return const HomeSavedLayouts();
      }

      List<HomeLayoutSlot?>? read(String key) => switch (decoded[key]) {
        final List rawSlots =>
          rawSlots.map(_decodeSlot).toList(growable: false),
        _ => null,
      };
      final pages = decoded['pages'];
      final seen = decoded['seen'];
      return HomeSavedLayouts(
        layouts: {
          for (final orientation in HomeOrientation.values)
            orientation: ?read(orientation.name),
        },
        unassigned: read('slots'),
        pages: {
          if (pages is Map)
            for (final orientation in HomeOrientation.values)
              if (pages[orientation.name] case final int count when count > 0)
                orientation: count,
        },
        drawer: decoded['drawer'] == true,
        sharedBottomRow: decoded['sharedBottomRow'] == true,
        addNewApps: decoded['addNewApps'] != false,
        seen: seen is List ? {...seen.whereType<String>()} : null,
      );
    } on Object {
      return const HomeSavedLayouts();
    }
  }

  /// The last save: each save starts once the one before it ended, so two
  /// saves made in one frame never write into the file at once.
  static Future<void> _lastSave = Future<void>.value();

  /// Saves [saved]. Saves land in the order they were made, each whole: a
  /// save writes a file beside the layout and renames it over the layout,
  /// so a reader never sees one save's bytes after another's.
  Future<void> saveLayouts(HomeSavedLayouts saved) {
    final payload = _encode(saved);
    return _lastSave = _lastSave.then((_) => _write(payload));
  }

  Future<void> _write(String payload) async {
    try {
      final file = await _paths.layoutFile();
      final next = File('${file.path}.next');
      await next.writeAsString(payload, flush: true);
      await next.rename(file.path);
    } on Object {
      // Layout persistence is best effort; the in-memory layout remains valid.
    }
  }

  String _encode(HomeSavedLayouts saved) {
    List<Object?> encode(List<HomeLayoutSlot?> slots) =>
        slots.map(_encodeSlot).toList(growable: false);
    final payload = jsonEncode({
      'version': 6,
      for (final MapEntry(:key, :value) in saved.layouts.entries)
        key.name: encode(value),
      if (saved.unassigned case final slots?) 'slots': encode(slots),
      if (saved.pages.isNotEmpty)
        'pages': {
          for (final MapEntry(:key, :value) in saved.pages.entries)
            key.name: value,
        },
      'drawer': saved.drawer,
      'sharedBottomRow': saved.sharedBottomRow,
      'addNewApps': saved.addNewApps,
      if (saved.seen case final seen?) 'seen': [...seen]..sort(),
    });
    return '$payload\n';
  }

  HomeLayoutSlot? _decodeSlot(Object? item) {
    if (item is String && item.isNotEmpty) {
      return HomeLayoutSlot(id: item);
    }

    if (item is Map) {
      final id = item['id'];
      if (id is! String || id.isEmpty) {
        return null;
      }
      final colSpan = item['colSpan'];
      final rowSpan = item['rowSpan'];
      final name = item['name'];
      final apps = item['apps'];
      return HomeLayoutSlot(
        id: id,
        colSpan: colSpan is int ? colSpan : null,
        rowSpan: rowSpan is int ? rowSpan : null,
        name: name is String ? name : null,
        children: apps is List
            ? List<String>.unmodifiable(apps.whereType<String>())
            : null,
      );
    }

    return null;
  }

  Object? _encodeSlot(HomeLayoutSlot? slot) {
    if (slot == null) {
      return null;
    }

    if (slot.children case final apps?) {
      return {'id': slot.id, 'name': slot.name, 'apps': apps};
    }
    if (slot.colSpan != null || slot.rowSpan != null) {
      return {'id': slot.id, 'colSpan': slot.colSpan, 'rowSpan': slot.rowSpan};
    }
    return slot.id;
  }
}

part of 'desktop_input_layout_publisher.dart';

/// Topmost-first input regions of layer surfaces and their popups, with
/// unique z values just above [zBand]: one per popup and one per root.
///
/// A layer is placed at its own geometry unless [rectOf] gives its rectangle,
/// as for a layer held by a window; a null rectangle leaves the layer out.
/// [clipRect] clips every region, mapping its source rectangle to match.
List<InputWindowRegion> desktopLayerInputRegions(
  List<DenialWindow> surfaces, {
  required int zBand,
  bool enabled = true,
  Rect? Function(DenialWindow surface)? rectOf,
  Rect? clipRect,
}) {
  if (!enabled) {
    return const <InputWindowRegion>[];
  }
  final regions = <InputWindowRegion>[];
  var nextZ =
      zBand +
      surfaces.fold<int>(0, (count, surface) {
        return count + surface.popupRoots.length + 1;
      });
  ({Rect rect, Rect sourceRect})? clipped(Rect rect, Rect sourceRect) =>
      clipRect == null
      ? (rect: rect, sourceRect: sourceRect)
      : desktopClipInputGeometryToRect(
          rect: rect,
          sourceRect: sourceRect,
          clipRect: clipRect,
        );
  for (var index = surfaces.length - 1; index >= 0; index -= 1) {
    final surface = surfaces[index];
    final geometry = rectOf == null ? surface.geometry : rectOf(surface);
    if (geometry == null) {
      continue;
    }
    for (final popup in surface.popupRootsFrontToBack) {
      final popupRect = surface.mapSurfaceRect(popup, geometry);
      if (popupRect.isEmpty) {
        continue;
      }
      final popupGeometry = clipped(
        popupRect,
        Rect.fromLTWH(0.0, 0.0, popup.surfaceWidth, popup.surfaceHeight),
      );
      if (popupGeometry == null) {
        continue;
      }
      regions.add(
        InputWindowRegion(
          window: surface,
          surfaceId: popup.surfaceId,
          rect: popupGeometry.rect,
          sourceRect: popupGeometry.sourceRect,
          z: nextZ--,
          geometryLocked: true,
        ),
      );
    }
    final rootGeometry = clipped(geometry, surface.contentCoordinateRect);
    if (rootGeometry == null) {
      continue;
    }
    regions.add(
      InputWindowRegion(
        window: surface,
        surfaceId: surface.objectId,
        rect: rootGeometry.rect,
        sourceRect: rootGeometry.sourceRect,
        z: nextZ--,
        geometryLocked: true,
      ),
    );
  }
  return regions;
}

/// The z values [desktopLayerInputRegions] takes for the layers of [held]
/// that a window holds on the side [below].
int _heldLayerRegionCount(List<DenialWindow> held, {required bool below}) =>
    held.fold<int>(
      0,
      (count, layer) => (layer.pet?.below ?? false) == below
          ? count + layer.popupRoots.length + 1
          : count,
    );

/// Compares only window and surface-layer fields that affect workspace
/// placement sync or native input routing, ignoring title-only and other
/// non-routing metadata updates.
bool _windowListsHaveSameRouting(
  List<DenialWindow> left,
  List<DenialWindow> right,
) {
  if (identical(left, right)) {
    return true;
  }
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (!_windowHasSameRouting(left[index], right[index])) {
      return false;
    }
  }
  return true;
}

bool _windowHasSameRouting(DenialWindow a, DenialWindow b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.objectId != b.objectId ||
      a.windowId != b.windowId ||
      a.surfaceId != b.surfaceId ||
      a.contentKind != b.contentKind ||
      a.isUserApp != b.isUserApp ||
      (a.textureId > 0) != (b.textureId > 0) ||
      a.width != b.width ||
      a.height != b.height ||
      a.surfaceX != b.surfaceX ||
      a.surfaceY != b.surfaceY ||
      a.surfaceWidth != b.surfaceWidth ||
      a.surfaceHeight != b.surfaceHeight ||
      a.geometryX != b.geometryX ||
      a.geometryY != b.geometryY ||
      a.geometryWidth != b.geometryWidth ||
      a.geometryHeight != b.geometryHeight ||
      a.contentX != b.contentX ||
      a.contentY != b.contentY ||
      a.contentWidth != b.contentWidth ||
      a.contentHeight != b.contentHeight ||
      a.monitorId != b.monitorId ||
      a.workspaceId != b.workspaceId ||
      a.transientParentObjectId != b.transientParentObjectId ||
      a.minimized != b.minimized ||
      a.maximized != b.maximized ||
      a.fullscreen != b.fullscreen ||
      a.pinned != b.pinned ||
      a.serverSideDecorated != b.serverSideDecorated ||
      a.clientTitleBar != b.clientTitleBar ||
      a.pet != b.pet) {
    return false;
  }
  return _surfaceLayersHaveSameRouting(a.surfaceLayers, b.surfaceLayers);
}

bool _surfaceLayersHaveSameRouting(
  List<DenialSurfaceLayer> left,
  List<DenialSurfaceLayer> right,
) {
  if (identical(left, right)) {
    return true;
  }
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    final a = left[index];
    final b = right[index];
    if (identical(a, b)) {
      continue;
    }
    if (a.surfaceId != b.surfaceId ||
        a.popupRootSurfaceId != b.popupRootSurfaceId ||
        a.role != b.role ||
        (a.textureId > 0) != (b.textureId > 0) ||
        a.surfaceX != b.surfaceX ||
        a.surfaceY != b.surfaceY ||
        a.surfaceWidth != b.surfaceWidth ||
        a.surfaceHeight != b.surfaceHeight ||
        a.compositionOrder != b.compositionOrder ||
        (a.opacity > 0) != (b.opacity > 0) ||
        (a.opacity == 1) != (b.opacity == 1) ||
        a.opaque != b.opaque) {
      return false;
    }
  }
  return true;
}

({Rect rect, Rect sourceRect})? desktopClipInputGeometryToRect({
  required Rect rect,
  required Rect sourceRect,
  required Rect clipRect,
}) {
  final clipped = rect.intersect(clipRect);
  if (clipped.isEmpty || rect.isEmpty || sourceRect.isEmpty) {
    return null;
  }
  final scaleX = sourceRect.width / rect.width;
  final scaleY = sourceRect.height / rect.height;
  return (
    rect: clipped,
    sourceRect: Rect.fromLTRB(
      sourceRect.left + (clipped.left - rect.left) * scaleX,
      sourceRect.top + (clipped.top - rect.top) * scaleY,
      sourceRect.right - (rect.right - clipped.right) * scaleX,
      sourceRect.bottom - (rect.bottom - clipped.bottom) * scaleY,
    ),
  );
}

/// Tracks complete shell-authored window rectangles crossing the native
/// bridge. Location is part of the identity: dropping a position-only update
/// leaves Rust hit testing and Flutter composition on different coordinates.
class DesktopWindowConfigureTracker {
  final Map<int, ({int left, int top, int width, int height})> _configured =
      <int, ({int left, int top, int width, int height})>{};

  Rect? update(
    int objectId,
    Rect contentRect, {
    required bool nativeDragActive,
  }) {
    final geometry = (
      left: contentRect.left.round().clamp(0, 16384),
      top: contentRect.top.round().clamp(0, 16384),
      width: contentRect.width.round().clamp(64, 16384),
      height: contentRect.height.round().clamp(64, 16384),
    );
    final previous = _configured[objectId];
    _configured[objectId] = geometry;
    if (previous == null) {
      // The native compositor owns initial placement and sizing. Seed from
      // the received geometry instead of echoing a newly discovered window.
      return null;
    }
    if (nativeDragActive) {
      // Rust is the sole writer during a native move/resize grab.
      return null;
    }
    if (previous == geometry) {
      return null;
    }
    return Rect.fromLTWH(
      geometry.left.toDouble(),
      geometry.top.toDouble(),
      geometry.width.toDouble(),
      geometry.height.toDouble(),
    );
  }

  void retainWindowIds(Set<int> activeObjectIds) {
    _configured.removeWhere(
      (objectId, _) => !activeObjectIds.contains(objectId),
    );
  }
}

List<Rect> _subtractFromAll(List<Rect> regions, Rect cut) {
  final result = <Rect>[];
  void add(Rect rect) {
    if (rect.width > 0.0 && rect.height > 0.0) {
      result.add(rect);
    }
  }

  // Append fragments directly instead of allocating a list for every source
  // rectangle, most of which often do not intersect this window at all.
  for (final source in regions) {
    final overlap = source.intersect(cut);
    if (overlap.isEmpty) {
      result.add(source);
      continue;
    }
    add(Rect.fromLTRB(source.left, source.top, source.right, overlap.top));
    add(
      Rect.fromLTRB(source.left, overlap.bottom, source.right, source.bottom),
    );
    add(Rect.fromLTRB(source.left, overlap.top, overlap.left, overlap.bottom));
    add(
      Rect.fromLTRB(overlap.right, overlap.top, source.right, overlap.bottom),
    );
  }
  return result;
}

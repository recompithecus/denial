import 'dart:convert';
import 'dart:typed_data';

import 'package:flat_buffers/flat_buffers.dart' as fb;
import 'package:flutter/widgets.dart';

import 'package:denial_wire_protocol/denial_denial.wire_generated.dart'
    as generated;

import '../core/utf8_size.dart';
import '../input/input_layout.dart';
import '../models/display_layout.dart';
import '../models/denial_drag_icon.dart';
import '../models/denial_cursor_state.dart';
import '../models/desktop_notification.dart' as model;
import '../models/input_device_capabilities.dart';
import '../models/keyboard_configuration.dart';
import '../models/shortcut_configuration.dart';
import '../models/system_tray_item.dart' as tray_model;
import '../models/denial_pet.dart';
import '../models/denial_widget.dart';
import '../models/denial_window.dart';
import '../models/denial_window_event.dart';
import '../models/denial_window_place.dart';

export 'package:denial_wire_protocol/denial_denial.wire_generated.dart';

part 'denial_wire_aligned_builders.dart';
part 'wire_requests.dart';
part 'wire_configuration.dart';
part 'wire_events.dart';

const int denialWireVersion = 1;
const int denialWireMaxBytes = 1024 * 1024;
const int denialWireMaxWindows = 4096;
const int denialWireMaxRegions = 8192;
const int denialWireMaxSurfaces = 32768;
const int denialWireMaxStringLength = 4096;
const int denialWireMaxNotificationActions = 16;
const int denialWireMaxNotificationMessages = 5;
const int denialWireMaxNotificationImageBytes = 512 * 1024;
const int denialWireMaxTrayIconBytes = 512 * 1024;
const int denialWireMaxLocalAppIdBytes = 256;
const int denialWireMaxLocalWindowTitleBytes = 1024;
const int denialWireMaxSettingsDocumentBytes = 256 * 1024;
const int denialWireMaxWidgets = 256;
const int denialWireMaxWidgetSizes = 16;
const int denialWireMaxWidgetGestureRegions = 64;
const int denialWireMaxWidgetIdBytes = 128;
const int denialWireMaxWidgetKindBytes = 256;
const double denialWireMaxSystemBarThickness = 512;

/// How many reservations besides the system bar's the shell may make.
const int denialWireMaxWorkAreaReservations = 16;
const double denialWireMaxMaximizePadding = 256;
const int _maxShortcutBindings = 256;
const int _maxShortcutInputs = 256;
const int _maxShortcutCommandArguments = 64;

const String denialWireToNativeChannel = 'denial/wire/to_native';
const String denialWireToFlutterChannel = 'denial/wire/to_flutter';

const int _inputLayoutKeyboardCapture = 1 << 0;
const int _inputLayoutExclusiveShell = 1 << 1;
const int _inputLayoutObserveClientPointerPresses = 1 << 2;
const int _inputLayoutPresentationSpecified = 1 << 3;
const int _inputLayoutMobilePresentation = 1 << 4;
const int _inputWindowVisible = 1 << 0;
const int _inputWindowHitTestDisabled = 1 << 1;
const int _inputWindowGeometryLocked = 1 << 2;
const int _inputWindowSharedTouch = 1 << 3;
const int _inputWindowPhoneSplitFirst = 1 << 4;
const int _inputWindowPhoneSplitSecond = 1 << 5;
const int _inputWindowPhoneSplitLowerFocused = 1 << 6;
const int _widgetAppearanceOnLightBackground = 1 << 0;
const int _keyboardCtrl = 1 << 0;
const int _keyboardPressed = 1 << 1;
const int _keyboardReleased = 1 << 2;
const int _placementPacketBytes = 80;
const int _dragIconPacketBytes = 128;
const int _placementPacketMagic = 0x504e4544; // DENP, little-endian.
const int _dragIconPacketMagic = 0x444e4544; // DEND, little-endian.
const int _structuredPacketMagic = 0x574e4544; // DENW, little-endian.

enum DenialKeyboardKeyPhase { tap, pressed, released }

bool isDenialPlacementPacket(ByteData? data) {
  return data != null &&
      data.lengthInBytes >= 4 &&
      data.getUint32(0, Endian.little) == _placementPacketMagic;
}

bool isDenialDragIconPacket(ByteData? data) {
  return data != null &&
      data.lengthInBytes >= 4 &&
      data.getUint32(0, Endian.little) == _dragIconPacketMagic;
}

class DenialDecodedEnvelope {
  const DenialDecodedEnvelope({
    required this.sequence,
    required this.requestId,
    required this.payloadType,
    required this.payload,
  });

  final int sequence;
  final int requestId;
  final generated.PayloadTypeId payloadType;
  final Object payload;
}

abstract class _WireState {
  Map<int, DenialWindow>? _publishedWindows;
  List<DenialWindow>? _publishedWindowList;
  List<DenialWidget> _publishedWidgets = const <DenialWidget>[];
  int _lastWindowSequence = 0;
  int _nextSequence = 1;
  int _lastPlacementSequence = 0;
  int _lastDragIconSequence = 0;
  int rejectedStructuredMessages = 0;
  int rejectedPlacementPackets = 0;
  int rejectedDragIconPackets = 0;

  Uint8List _encodeEnvelope(
    generated.PayloadTypeId payloadType,
    fb.ObjectBuilder payload, {
    int requestId = 0,
  }) {
    final bytes = generated.EnvelopeObjectBuilder(
      protocolVersion: denialWireVersion,
      sequence: _takeSequence(),
      requestId: requestId,
      payloadType: payloadType,
      payload: payload,
    ).toBytes('DENW');
    if (bytes.length > denialWireMaxBytes) {
      throw StateError('Denial wire message exceeds 1 MiB');
    }
    return bytes;
  }

  int _takeSequence() {
    final sequence = _nextSequence;
    _nextSequence = sequence >= 0x7ffffffffffffffe ? 1 : sequence + 1;
    return sequence;
  }
}

class DenialWireCodec extends _WireState
    with _WireRequests, _WireConfiguration, _WireEvents {
  List<DenialWindow>? decodeWindows(
    generated.WindowSnapshot snapshot, {
    int sequence = 0,
  }) {
    // An outstanding full-list response may arrive after a newer publication.
    // It must not roll back the base used by subsequent deltas.
    if (sequence > 0 && sequence < _lastWindowSequence) {
      return _publishedWindowList;
    }
    final source = snapshot.windows ?? const <generated.Window>[];
    final delta = snapshot.delta;
    final order = snapshot.windowOrder ?? const <int>[];
    if (order.length > denialWireMaxWindows) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final orderedIds = order.toSet();
    if ((delta && _publishedWindows == null) ||
        (delta &&
            (orderedIds.length != order.length ||
                order.any((id) => id <= 0))) ||
        (!delta && order.isNotEmpty)) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final restoredSource = snapshot.restoredWindowIds ?? const <int>[];
    final restoredWindowIds = <int>{};
    if (source.length > denialWireMaxWindows ||
        restoredSource.length > (delta ? order.length : source.length) ||
        restoredSource.any(
          (windowId) => windowId <= 0 || !restoredWindowIds.add(windowId),
        )) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final windows = <DenialWindow>[];
    final windowIds = <int>{};
    var surfaceCount = 0;
    for (final window in source) {
      final objectId = window.objectId;
      final surfaceId = window.surfaceId;
      final windowId = window.windowId;
      final width = window.width;
      final height = window.height;
      final title = window.title ?? '';
      final appId = window.appId ?? '';
      if (objectId <= 0 ||
          surfaceId <= 0 ||
          windowId <= 0 ||
          !windowIds.add(windowId) ||
          width <= 0 ||
          height <= 0 ||
          title.length > denialWireMaxStringLength ||
          appId.length > denialWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final sourceLayers = window.surfaces ?? const <generated.SurfaceLayer>[];
      final textureId = window.textureId;
      final contentKind = switch (window.contentKind) {
        generated.WindowContentKind.SurfaceTree =>
          DenialWindowContentKind.surfaceTree,
        generated.WindowContentKind.LocalFlutter =>
          DenialWindowContentKind.localFlutter,
        generated.WindowContentKind.LayerShellBackground =>
          DenialWindowContentKind.layerShellBackground,
        generated.WindowContentKind.LayerShellBottom =>
          DenialWindowContentKind.layerShellBottom,
        generated.WindowContentKind.LayerShellTop =>
          DenialWindowContentKind.layerShellTop,
        generated.WindowContentKind.LayerShellOverlay =>
          DenialWindowContentKind.layerShellOverlay,
        generated.WindowContentKind.PopupSurface =>
          DenialWindowContentKind.popupSurface,
      };
      if (contentKind == DenialWindowContentKind.localFlutter &&
          (textureId != 0 || sourceLayers.isNotEmpty)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      surfaceCount += sourceLayers.length;
      if (surfaceCount > denialWireMaxSurfaces) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final surfaceIds = <int>{};
      final layers = <DenialSurfaceLayer>[];
      var lastCompositionOrder = -1;
      for (final sourceLayer in sourceLayers) {
        final layer = _decodeSurfaceLayer(sourceLayer);
        if (!_validSurfaceLayer(layer) ||
            !surfaceIds.add(layer.surfaceId) ||
            layer.compositionOrder < lastCompositionOrder) {
          rejectedStructuredMessages += 1;
          return null;
        }
        lastCompositionOrder = layer.compositionOrder;
        layers.add(layer);
      }
      final nativeClient = window.clientTexture;
      final clientTexture = nativeClient == null
          ? null
          : DenialClientTexture(
              textureId: nativeClient.textureId,
              width: nativeClient.width,
              height: nativeClient.height,
              sourceWidth: nativeClient.sourceWidth,
              sourceHeight: nativeClient.sourceHeight,
            );
      final transientParentId = window.transientParentId;
      final decoded = DenialWindow(
        objectId: objectId,
        objectKind: window.objectKind == generated.ObjectKind.Surface
            ? 'surface'
            : 'root_surface',
        surfaceId: surfaceId,
        windowId: windowId,
        textureId: textureId,
        title: title,
        appId: appId,
        width: width,
        height: height,
        surfaceX: window.surfaceX,
        surfaceY: window.surfaceY,
        surfaceWidth: window.surfaceWidth,
        surfaceHeight: window.surfaceHeight,
        textureSourceX: window.textureSourceX,
        textureSourceY: window.textureSourceY,
        textureSourceWidth: window.textureSourceWidth,
        textureSourceHeight: window.textureSourceHeight,
        geometryX: window.geometryX,
        geometryY: window.geometryY,
        geometryWidth: window.geometryWidth,
        geometryHeight: window.geometryHeight,
        monitorId: window.monitorId,
        workspaceId: window.workspaceId,
        transientParentObjectId: transientParentId == 0
            ? null
            : transientParentId,
        minimized: window.minimized,
        fullscreen: window.fullscreen,
        maximized: window.maximized,
        transform: window.transform,
        scale120: window.scale120,
        pinned: window.pinned,
        suppressAnimations: window.suppressAnimations,
        restoredAcrossFlutterRestart: restoredWindowIds.contains(windowId),
        serverSideDecorated: window.serverSideDecorated,
        opacity: window.opacity,
        statusColorArgb: window.hasStatusColor ? window.statusColorArgb : null,
        contentX: window.contentX,
        contentY: window.contentY,
        contentWidth: window.contentWidth,
        contentHeight: window.contentHeight,
        surfaceLayers: List<DenialSurfaceLayer>.unmodifiable(layers),
        clientTexture: clientTexture,
        contentKind: contentKind,
        opacityClass: switch (window.opacityClass) {
          generated.WindowOpacityClass.BorderAlphaOnly =>
            DenialWindowOpacityClass.borderAlphaOnly,
          generated.WindowOpacityClass.FullyOpaque =>
            DenialWindowOpacityClass.fullyOpaque,
          generated.WindowOpacityClass.ContentTranslucent =>
            DenialWindowOpacityClass.contentTranslucent,
        },
        pet: window.pet
            ? DenialPet(
                holds: window.petHolds,
                anchor: Offset(window.petAnchorX, window.petAnchorY),
                below: window.petBelow,
                dragged: window.petDragged,
                held: switch (DenialWindowHold.fromValue(window.heldHold)) {
                  final hold? when window.heldByWindowId != 0 => DenialPetHold(
                    windowId: window.heldByWindowId,
                    hold: hold,
                    share: window.heldShare,
                  ),
                  // A hold this shell does not know leaves the pet free.
                  _ => null,
                },
              )
            : null,
        keyboardInset: window.keyboardInset,
        clientTitleBar: window.clientTitleBar,
        wantsAttention: window.wantsAttention,
        ambientFrame: window.ambient ? window.ambientFrame : null,
      );
      // FlatBuffers getters parse their field on each access. Validate the
      // materialized snapshot so geometry and layer fields are read only once.
      if (!_finiteWindow(decoded)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      windows.add(decoded);
    }
    if (delta && !orderedIds.containsAll(windowIds)) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final changed = {for (final window in windows) window.windowId: window};
    final merged = <DenialWindow>[];
    for (final id in delta ? order : windows.map((window) => window.windowId)) {
      final next = changed[id] ?? _publishedWindows?[id];
      if (next == null ||
          next.restoredAcrossFlutterRestart != restoredWindowIds.contains(id)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final previous = _publishedWindows?[id];
      merged.add(previous == next ? previous! : next);
    }
    if (!(delta ? orderedIds : windowIds).containsAll(restoredWindowIds) ||
        merged.fold<int>(
              0,
              (count, window) => count + window.surfaceLayers.length,
            ) >
            denialWireMaxSurfaces) {
      rejectedStructuredMessages += 1;
      return null;
    }
    // Commit only after validating the whole update. Unchanged windows (and
    // their layer lists) retain identity; omitted delta IDs are removed.
    _publishedWindows = {for (final window in merged) window.windowId: window};
    if (sequence > 0) _lastWindowSequence = sequence;
    return _publishedWindowList = List<DenialWindow>.unmodifiable(merged);
  }

  List<DenialWidget>? decodeWidgets(
    generated.WindowSnapshot snapshot, {
    int sequence = 0,
  }) {
    if (sequence > 0 && sequence < _lastWindowSequence) {
      return _publishedWidgets;
    }
    if (!snapshot.widgetsIncluded) {
      return _publishedWidgets;
    }
    final source = snapshot.widgets ?? const <generated.WidgetDescription>[];
    if (source.length > denialWireMaxWidgets) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final decoded = <DenialWidget>[];
    final seenIds = <int>{};
    for (final widget in source) {
      final widgetId = widget.widgetId;
      final instanceId = widget.instanceId ?? '';
      final providerId = widget.providerId ?? '';
      final kind = widget.kind ?? '';
      if (widgetId <= 0 ||
          !seenIds.add(widgetId) ||
          instanceId.isEmpty ||
          providerId.isEmpty ||
          kind.isEmpty ||
          instanceId.length > denialWireMaxStringLength ||
          providerId.length > denialWireMaxStringLength ||
          kind.length > denialWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final sourceLayers = widget.surfaces ?? const <generated.SurfaceLayer>[];
      final layers = <DenialSurfaceLayer>[];
      for (final sourceLayer in sourceLayers) {
        final layer = _decodeSurfaceLayer(sourceLayer);
        if (!_validSurfaceLayer(layer)) {
          rejectedStructuredMessages += 1;
          return null;
        }
        layers.add(layer);
      }
      final rawRegions =
          widget.gestureRegions ?? const <generated.WidgetGestureRegion>[];
      if (rawRegions.length > denialWireMaxWidgetGestureRegions) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final gestureRegions = <DenialWidgetGestureRegion>[];
      for (final region in rawRegions) {
        final r = region.rect;
        if (r == null) continue;
        final rect = Rect.fromLTWH(r.x, r.y, r.width, r.height);
        if (!_validRect(rect)) continue;
        final axis = switch (region.axis) {
          generated.WidgetAxis.Vertical => DenialWidgetAxis.vertical,
          generated.WidgetAxis.Horizontal => DenialWidgetAxis.horizontal,
        };
        gestureRegions.add(DenialWidgetGestureRegion(axis: axis, rect: rect));
      }
      final status = switch (widget.status) {
        generated.WidgetStatus.Loading => DenialWidgetStatus.loading,
        generated.WidgetStatus.Ready => DenialWidgetStatus.ready,
        generated.WidgetStatus.NeedsSetup => DenialWidgetStatus.needsSetup,
        generated.WidgetStatus.Unavailable => DenialWidgetStatus.unavailable,
        generated.WidgetStatus.Gone => DenialWidgetStatus.gone,
      };
      final snapshotPath = widget.snapshotPath;
      decoded.add(
        DenialWidget(
          widgetId: widgetId,
          instanceId: instanceId,
          providerId: providerId,
          kind: kind,
          surfaceId: widget.surfaceId,
          textureId: widget.textureId,
          width: widget.width,
          height: widget.height,
          surfaceWidth: widget.surfaceWidth,
          surfaceHeight: widget.surfaceHeight,
          textureSourceX: widget.textureSourceX,
          textureSourceY: widget.textureSourceY,
          textureSourceWidth: widget.textureSourceWidth,
          textureSourceHeight: widget.textureSourceHeight,
          transform: widget.transform,
          scale120: widget.scale120 > 0 ? widget.scale120 : 120,
          surfaceLayers: List<DenialSurfaceLayer>.unmodifiable(layers),
          status: status,
          statusFlags: widget.statusFlags,
          liveSurface: widget.liveSurface,
          sourceConnected: widget.sourceConnected,
          gestureRegions: List<DenialWidgetGestureRegion>.unmodifiable(
            gestureRegions,
          ),
          snapshotPath: snapshotPath != null && snapshotPath.isNotEmpty
              ? snapshotPath
              : null,
          snapshotGeneration: widget.snapshotGeneration,
        ),
      );
    }
    return _publishedWidgets = List<DenialWidget>.unmodifiable(decoded);
  }

  DenialWidgetEvent? decodeWidgetEvent(generated.WidgetEvent event) {
    final providerId = event.providerId ?? '';
    if (providerId.isEmpty || providerId.length > denialWireMaxWidgetIdBytes) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return switch (event.kind) {
      generated.WidgetEventKind.SourceConnected =>
        DenialWidgetSourceConnectedEvent(providerId: providerId),
      generated.WidgetEventKind.SourceDisconnected =>
        DenialWidgetSourceDisconnectedEvent(providerId: providerId),
      generated.WidgetEventKind.CatalogChanged =>
        DenialWidgetCatalogChangedEvent(
          providerId: providerId,
          generation: event.generation,
        ),
      generated.WidgetEventKind.PreviewReady => DenialWidgetPreviewReadyEvent(
        providerId: providerId,
        serial: event.serial,
        widgetKind: event.widgetKind ?? '',
      ),
      generated.WidgetEventKind.PreviewFailed => DenialWidgetPreviewFailedEvent(
        providerId: providerId,
        serial: event.serial,
        widgetKind: event.widgetKind ?? '',
      ),
    };
  }

  DisplayLayout? decodeDisplayLayout(generated.DisplayLayout layout) {
    final origin = layout.globalOrigin;
    final logicalSize = layout.logicalSize;
    final pixelSize = layout.pixelSize;
    final sourceOutputs = layout.outputs ?? const <generated.DisplayOutput>[];
    if (origin == null ||
        logicalSize == null ||
        pixelSize == null ||
        sourceOutputs.length > denialWireMaxWindows ||
        !origin.x.isFinite ||
        !origin.y.isFinite ||
        !logicalSize.width.isFinite ||
        !logicalSize.height.isFinite ||
        !pixelSize.width.isFinite ||
        !pixelSize.height.isFinite ||
        !layout.engineScale.isFinite ||
        logicalSize.width <= 0.0 ||
        logicalSize.height <= 0.0 ||
        pixelSize.width <= 0.0 ||
        pixelSize.height <= 0.0 ||
        layout.engineScale <= 0.0 ||
        !layout.systemBarThickness.isFinite ||
        layout.systemBarThickness < 0.0 ||
        !layout.maximizePadding.isFinite ||
        layout.maximizePadding < 0.0) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final outputs = <DisplayOutput>[];
    final outputIds = <int>{};
    for (final output in sourceOutputs) {
      final rect = output.logicalRect;
      final outputPixels = output.pixelSize;
      final name = output.name ?? '';
      if (rect == null ||
          outputPixels == null ||
          name.length > denialWireMaxStringLength ||
          !rect.x.isFinite ||
          !rect.y.isFinite ||
          !rect.width.isFinite ||
          !rect.height.isFinite ||
          !outputPixels.width.isFinite ||
          !outputPixels.height.isFinite ||
          !output.scale.isFinite ||
          !output.refreshRate.isFinite ||
          rect.width <= 0.0 ||
          rect.height <= 0.0 ||
          outputPixels.width <= 0.0 ||
          outputPixels.height <= 0.0 ||
          output.scale <= 0.0 ||
          output.refreshRate <= 0.0 ||
          output.activeWorkspace < 1 ||
          output.activeWorkspace > 9 ||
          output.monitorId < 0 ||
          !outputIds.add(output.monitorId)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      outputs.add(
        DisplayOutput(
          monitorId: output.monitorId,
          name: name,
          logicalRect: Rect.fromLTWH(rect.x, rect.y, rect.width, rect.height),
          pixelSize: Size(outputPixels.width, outputPixels.height),
          scale: output.scale,
          refreshRate: output.refreshRate,
          activeWorkspace: output.activeWorkspace,
        ),
      );
    }

    final encodedMonitorIds = layout.systemBarMonitorIds;
    final systemBarMonitorIds =
        encodedMonitorIds == null || encodedMonitorIds.isEmpty
        ? layout.systemBarMonitorId < 0
              ? const <int>[]
              : <int>[layout.systemBarMonitorId]
        : List<int>.of(encodedMonitorIds);
    if (systemBarMonitorIds.length > outputs.length ||
        systemBarMonitorIds.any(
          (monitorId) => !outputIds.contains(monitorId),
        ) ||
        systemBarMonitorIds.toSet().length != systemBarMonitorIds.length) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final sourceReservations =
        layout.workAreaReservations ?? const <generated.WorkAreaReservation>[];
    if (sourceReservations.length > denialWireMaxWorkAreaReservations ||
        sourceReservations.any(
          (reservation) =>
              !reservation.thickness.isFinite || reservation.thickness < 0.0,
        )) {
      rejectedStructuredMessages += 1;
      return null;
    }
    // Native keeps every reservation, in order, so per-output thicknesses
    // line up; one whose outputs are all gone carries no monitor ids.
    final edgeReservations = <EdgeReservation>[
      for (final reservation in sourceReservations)
        EdgeReservation(
          side: _systemBarSide(reservation.side),
          thickness: reservation.thickness,
          monitorIds: List<int>.unmodifiable(
            (reservation.monitorIds ?? const <int>[]).where(outputIds.contains),
          ),
        ),
    ];

    return DisplayLayout(
      epoch: layout.epoch,
      globalOrigin: Offset(origin.x, origin.y),
      logicalSize: Size(logicalSize.width, logicalSize.height),
      pixelSize: Size(pixelSize.width, pixelSize.height),
      engineScale: layout.engineScale,
      tickerMonitorId: layout.tickerMonitorId,
      systemBarMonitorId: layout.systemBarMonitorId,
      systemBarMonitorIds: List<int>.unmodifiable(systemBarMonitorIds),
      systemBarSide: _systemBarSide(layout.systemBarSide),
      systemBarThickness: layout.systemBarThickness,
      maximizePadding: layout.maximizePadding,
      outputs: List<DisplayOutput>.unmodifiable(outputs),
      edgeReservations: List<EdgeReservation>.unmodifiable(edgeReservations),
    );
  }

  static SystemBarSide _systemBarSide(generated.SystemBarSide side) =>
      switch (side) {
        generated.SystemBarSide.Right => SystemBarSide.right,
        generated.SystemBarSide.Top => SystemBarSide.top,
        generated.SystemBarSide.Bottom => SystemBarSide.bottom,
        generated.SystemBarSide.Hidden => SystemBarSide.hidden,
        generated.SystemBarSide.Left => SystemBarSide.left,
      };
}

part of 'denial_wire.dart';

mixin _WireRequests on _WireState {
  Uint8List? encodePluginActionCatalog(
    int generation,
    List<Map<String, Object>> actions,
  ) => _encodeEnvelope(
    generated.PayloadTypeId.PluginActionCatalog,
    generated.PluginActionCatalogObjectBuilder(
      generation: generation,
      actionsJson: jsonEncode(actions),
    ),
  );

  Uint8List? encodeSettingsPages(String pagesJson) => _encodeEnvelope(
    generated.PayloadTypeId.PluginSettingsPages,
    generated.PluginSettingsPagesObjectBuilder(pagesJson: pagesJson),
  );

  Uint8List? encodeWindowRules(String rulesJson) => _encodeEnvelope(
    generated.PayloadTypeId.PluginWindowRules,
    generated.PluginWindowRulesObjectBuilder(rulesJson: rulesJson),
  );

  /// The hold a pet the user drags takes if let go now, or none.
  Uint8List? encodePetHold(int petId, DenialPetHold? hold) {
    if (petId <= 0 ||
        (hold != null &&
            (hold.windowId <= 0 ||
                !hold.share.isFinite ||
                hold.share < 0.0 ||
                hold.share > 1.0))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.PetRequest,
      generated.PetRequestObjectBuilder(
        kind: generated.PetRequestKind.Hold,
        petId: petId,
        windowId: hold?.windowId ?? 0,
        hold: hold?.hold.value ?? 0,
        share: hold?.share ?? 0.0,
      ),
    );
  }

  /// How fast a held pet moves on screen, in logical px/s.
  Uint8List? encodePetCarried(int petId, Offset velocity) {
    if (petId <= 0 || !velocity.isFinite) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.PetRequest,
      generated.PetRequestObjectBuilder(
        kind: generated.PetRequestKind.Carried,
        petId: petId,
        velocityX: velocity.dx,
        velocityY: velocity.dy,
      ),
    );
  }

  Uint8List? encodeThemeAccent(int argb) {
    if (argb < 0 || argb > 0xffffffff) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.ThemeState,
      generated.ThemeStateObjectBuilder(accentSrgb: argb & 0x00ffffff),
    );
  }

  Uint8List? encodeInputLayout(InputLayoutSnapshot snapshot) {
    if (snapshot.shellRegions.length > denialWireMaxRegions ||
        snapshot.softwareKeyboardRegions.length > denialWireMaxRegions ||
        snapshot.edgeSwipeRegions.length > denialWireMaxRegions ||
        snapshot.windows.length > denialWireMaxRegions ||
        snapshot.visibleSurfaceIds.length > denialWireMaxSurfaces ||
        snapshot.visibleSurfaceIds.any((surfaceId) => surfaceId <= 0)) {
      return null;
    }

    final shellRegions = <generated.WireRectObjectBuilder>[];
    for (final rect in snapshot.shellRegions) {
      if (!_validRect(rect)) {
        return null;
      }
      shellRegions.add(_rectBuilder(rect));
    }

    final softwareKeyboardRegions = <generated.WireRectObjectBuilder>[];
    for (final rect in snapshot.softwareKeyboardRegions) {
      if (!_validRect(rect)) {
        return null;
      }
      softwareKeyboardRegions.add(_rectBuilder(rect));
    }

    final edgeSwipeRegions = <generated.EdgeSwipeRegionObjectBuilder>[];
    for (final region in snapshot.edgeSwipeRegions) {
      if (!_validRect(region.rect)) {
        return null;
      }
      edgeSwipeRegions.add(
        generated.EdgeSwipeRegionObjectBuilder(
          rect: _rectBuilder(region.rect),
          edge: switch (region.edge) {
            InputEdge.left => generated.InputEdge.Left,
            InputEdge.right => generated.InputEdge.Right,
            InputEdge.top => generated.InputEdge.Top,
            InputEdge.bottom => generated.InputEdge.Bottom,
          },
        ),
      );
    }

    final orderedWindows = _inputWindowsAreOrdered(snapshot.windows)
        ? snapshot.windows
        : (snapshot.windows.toList(growable: false)
            ..sort(_compareInputWindows));
    final windows = <generated.InputWindowRegionObjectBuilder>[];
    for (final window in orderedWindows) {
      if (window.window.objectId <= 0 ||
          window.targetSurfaceId <= 0 ||
          window.window.windowId <= 0 ||
          !_validRect(window.rect) ||
          !_validRect(window.sourceRect)) {
        return null;
      }
      var flags = 0;
      if (window.visible) {
        flags |= _inputWindowVisible;
      }
      // Preserve the JSON protocol's safe default: a missing input flag means
      // the visible client is hit-testable. Only explicit opt-out sets a bit.
      if (!window.hitTest) {
        flags |= _inputWindowHitTestDisabled;
      }
      if (window.geometryLocked) {
        flags |= _inputWindowGeometryLocked;
      }
      if (window.phoneSplit case final split?) {
        if (split.share <= 0 || split.share >= 10000) return null;
        flags |= split.first ? 1 << 3 : 1 << 4;
        if (split.lowerFocused) flags |= 1 << 5;
        flags |= split.share << 16;
      }
      windows.add(
        generated.InputWindowRegionObjectBuilder(
          objectId: window.window.objectId,
          surfaceId: window.targetSurfaceId,
          windowId: window.window.windowId,
          rect: _rectBuilder(window.rect),
          sourceRect: _rectBuilder(window.sourceRect),
          z: window.z,
          flags: flags,
        ),
      );
    }

    var flags = 0;
    if (snapshot.keyboardCapture) {
      flags |= _inputLayoutKeyboardCapture;
    }
    if (snapshot.exclusiveShellMode) {
      flags |= _inputLayoutExclusiveShell;
    }
    if (snapshot.observeClientPointerPresses) {
      flags |= _inputLayoutObserveClientPointerPresses;
    }
    if (snapshot.mobilePresentation case final mobile?) {
      flags |= _inputLayoutPresentationSpecified;
      if (mobile) {
        flags |= _inputLayoutMobilePresentation;
      }
    }

    return _encodeEnvelope(
      generated.PayloadTypeId.InputLayout,
      _AlignedInputLayoutObjectBuilder(
        epoch: snapshot.epoch,
        flags: flags,
        shellRegions: shellRegions,
        windows: windows,
        visibleSurfaceIds: snapshot.visibleSurfaceIds,
        softwareKeyboardRegions: softwareKeyboardRegions,
        edgeSwipeRegions: edgeSwipeRegions,
      ),
    );
  }

  Uint8List encodeWindowRequest(
    generated.WindowRequestKind kind, {
    int requestId = 0,
    int windowId = 0,
    Rect? geometry,
    String? appId,
    String? title,
    generated.SystemBarSide? systemBarSide,
    List<int>? systemBarMonitorIds,
    int flags = 0,
    int monitorId = -1,
    int workspaceId = 1,
    generated.WindowPlaceKind? placeKind,
    Rect? placeShare,
    DenialWindowFrameMargins? frameMargins,
    DenialWindowFrameMargins? maximizedFrameMargins,
  }) {
    return _encodeEnvelope(
      generated.PayloadTypeId.WindowRequest,
      generated.WindowRequestObjectBuilder(
        kind: kind,
        windowId: windowId,
        geometry: geometry == null ? null : _rectBuilder(geometry),
        appId: appId,
        title: title,
        systemBarSide: systemBarSide,
        systemBarMonitorIds: systemBarMonitorIds,
        flags: flags,
        monitorId: monitorId,
        workspaceId: workspaceId,
        windowDeltas: kind == generated.WindowRequestKind.ListWindows,
        placeKind: placeKind,
        placeShare: placeShare == null ? null : _rectBuilder(placeShare),
        frameMargins: frameMargins == null
            ? null
            : _insetsBuilder(frameMargins),
        maximizedFrameMargins: maximizedFrameMargins == null
            ? null
            : _insetsBuilder(maximizedFrameMargins),
      ),
      requestId: requestId,
    );
  }

  /// A place for [windowId], applied or only resolved. Native answers under
  /// [requestId]. Null when the place cannot be put on the wire.
  Uint8List? encodeWindowPlace({
    required int requestId,
    required int windowId,
    required DenialWindowPlace place,
    required bool apply,
  }) {
    if (requestId <= 0 || windowId <= 0) {
      return null;
    }
    final kind = apply
        ? generated.WindowRequestKind.PlaceWindow
        : generated.WindowRequestKind.ResolveWindowPlace;
    bool validMonitor(int? monitorId) => monitorId == null || monitorId >= 0;
    switch (place) {
      case DenialFreeWindowPlace(:final frame):
        if (!_validRect(frame)) {
          return null;
        }
        return encodeWindowRequest(
          kind,
          requestId: requestId,
          windowId: windowId,
          placeKind: generated.WindowPlaceKind.Free,
          geometry: denialWireWindowGeometry(frame),
        );
      case DenialAreaWindowPlace(:final share, :final monitorId):
        // The slack only absorbs thirds and the like written as doubles.
        const slack = 1e-9;
        if (!_validRect(share) ||
            share.left < 0.0 ||
            share.top < 0.0 ||
            share.right > 1.0 + slack ||
            share.bottom > 1.0 + slack ||
            !validMonitor(monitorId)) {
          return null;
        }
        return encodeWindowRequest(
          kind,
          requestId: requestId,
          windowId: windowId,
          monitorId: monitorId ?? -1,
          placeKind: generated.WindowPlaceKind.Area,
          placeShare: share,
        );
      case DenialFullscreenWindowPlace(:final monitorId):
        if (!validMonitor(monitorId)) {
          return null;
        }
        return encodeWindowRequest(
          kind,
          requestId: requestId,
          windowId: windowId,
          monitorId: monitorId ?? -1,
          placeKind: generated.WindowPlaceKind.Fullscreen,
        );
      case DenialRestoreWindowPlace():
        return encodeWindowRequest(
          kind,
          requestId: requestId,
          windowId: windowId,
          placeKind: generated.WindowPlaceKind.Restore,
        );
    }
  }

  /// Native's answer to a place, or null when it is not one.
  DenialWindowPlaceResult? decodeWindowPlaceResult(
    generated.WindowResponse response,
  ) {
    if (response.kind != generated.WindowResponseKind.Place ||
        response.windowId <= 0) {
      return null;
    }
    final status = switch (response.placeStatus) {
      generated.WindowPlaceStatus.Applied => DenialWindowPlaceStatus.applied,
      generated.WindowPlaceStatus.Adjusted => DenialWindowPlaceStatus.adjusted,
      generated.WindowPlaceStatus.Refused => DenialWindowPlaceStatus.refused,
    };
    final frame = response.frame;
    final geometry = response.geometry;
    if (status == DenialWindowPlaceStatus.refused ||
        !response.success ||
        frame == null ||
        geometry == null) {
      return DenialWindowPlaceResult.refused(response.windowId);
    }
    final frameRect = Rect.fromLTWH(
      frame.x,
      frame.y,
      frame.width,
      frame.height,
    );
    final contentRect = Rect.fromLTWH(
      geometry.x,
      geometry.y,
      geometry.width,
      geometry.height,
    );
    if (!_validRect(frameRect) || !_validRect(contentRect)) {
      return DenialWindowPlaceResult.refused(response.windowId);
    }
    return DenialWindowPlaceResult(
      windowId: response.windowId,
      status: status,
      frame: frameRect,
      contentRect: contentRect,
      monitorId: response.monitorId < 0 ? null : response.monitorId,
    );
  }

  /// Hands the pointer press the shell holds to a native drag of [windowId]:
  /// a move when [resize] is null, else a resize of that edge or corner.
  Uint8List? encodeWindowDrag(int windowId, {DenialWindowResizeEdge? resize}) {
    if (windowId <= 0) {
      return null;
    }
    if (resize == null) {
      return encodeWindowRequest(
        generated.WindowRequestKind.BeginWindowMove,
        windowId: windowId,
      );
    }
    const top = 1;
    const bottom = 2;
    const left = 4;
    const right = 8;
    return encodeWindowRequest(
      generated.WindowRequestKind.BeginWindowResize,
      windowId: windowId,
      flags: switch (resize) {
        DenialWindowResizeEdge.top => top,
        DenialWindowResizeEdge.bottom => bottom,
        DenialWindowResizeEdge.left => left,
        DenialWindowResizeEdge.right => right,
        DenialWindowResizeEdge.topLeft => top | left,
        DenialWindowResizeEdge.topRight => top | right,
        DenialWindowResizeEdge.bottomLeft => bottom | left,
        DenialWindowResizeEdge.bottomRight => bottom | right,
      },
    );
  }

  /// The frame the shell draws around decorated windows, and around
  /// maximized ones when that differs from none.
  /// With [monitorId], on that output only.
  Uint8List? encodeWindowFrame(
    DenialWindowFrameMargins margins, {
    DenialWindowFrameMargins? maximized,
    int? monitorId,
  }) {
    if (!margins.isValid ||
        !(maximized?.isValid ?? true) ||
        (monitorId != null && monitorId < 0)) {
      return null;
    }
    return encodeWindowRequest(
      generated.WindowRequestKind.ConfigureWindowFrame,
      monitorId: monitorId ?? -1,
      frameMargins: margins,
      maximizedFrameMargins: maximized,
    );
  }

  /// The system bar's thickness and the maximize padding on the output
  /// [monitorId] alone, where they differ from every output's; both null
  /// forgets them. Native answers with the display layout under [requestId].
  Uint8List? encodeOutputWorkArea({
    required int requestId,
    required int monitorId,
    double? systemBarThickness,
    double? maximizePadding,
    List<double> reservationThicknesses = const <double>[],
  }) {
    final clear = systemBarThickness == null && maximizePadding == null;
    if (requestId <= 0 ||
        monitorId < 0 ||
        reservationThicknesses.length > denialWireMaxWorkAreaReservations ||
        reservationThicknesses.any(
          (thickness) =>
              !thickness.isFinite ||
              thickness < 0 ||
              thickness > denialWireMaxSystemBarThickness,
        ) ||
        (!clear &&
            (systemBarThickness == null ||
                maximizePadding == null ||
                !systemBarThickness.isFinite ||
                systemBarThickness < 0 ||
                systemBarThickness > denialWireMaxSystemBarThickness ||
                !maximizePadding.isFinite ||
                maximizePadding < 0 ||
                maximizePadding > denialWireMaxMaximizePadding))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.WindowRequest,
      _AlignedSystemBarRequestObjectBuilder(
        side: generated.SystemBarSide.Top,
        monitorIds: const <int>[],
        systemBarThickness: systemBarThickness ?? -1.0,
        maximizePadding: maximizePadding ?? -1.0,
        outputMonitorId: monitorId,
        reservationThicknesses: clear
            ? const <double>[]
            : List<double>.unmodifiable(reservationThicknesses),
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeSystemBarConfiguration({
    required int requestId,
    required SystemBarSide side,
    required List<int> monitorIds,
    required double systemBarThickness,
    required double maximizePadding,
    List<EdgeReservation> reservations = const <EdgeReservation>[],
  }) {
    final hidden = side == SystemBarSide.hidden;
    if (requestId <= 0 ||
        reservations.length > denialWireMaxWorkAreaReservations ||
        reservations.any(
          (reservation) =>
              reservation.side == SystemBarSide.hidden ||
              !reservation.thickness.isFinite ||
              reservation.thickness <= 0 ||
              reservation.thickness > denialWireMaxSystemBarThickness ||
              reservation.monitorIds.isEmpty ||
              reservation.monitorIds.any((monitorId) => monitorId < 0) ||
              reservation.monitorIds.toSet().length !=
                  reservation.monitorIds.length,
        ) ||
        (hidden ? monitorIds.isNotEmpty : monitorIds.isEmpty) ||
        monitorIds.length > denialWireMaxWindows ||
        monitorIds.any((monitorId) => monitorId < 0) ||
        monitorIds.toSet().length != monitorIds.length ||
        !systemBarThickness.isFinite ||
        (hidden ? systemBarThickness != 0 : systemBarThickness <= 0) ||
        systemBarThickness > denialWireMaxSystemBarThickness ||
        !maximizePadding.isFinite ||
        maximizePadding < 0 ||
        maximizePadding > denialWireMaxMaximizePadding) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.WindowRequest,
      _AlignedSystemBarRequestObjectBuilder(
        side: _wireSystemBarSide(side),
        monitorIds: List<int>.unmodifiable(monitorIds),
        systemBarThickness: systemBarThickness,
        maximizePadding: maximizePadding,
        reservations: [
          for (final reservation in reservations)
            (
              side: _wireSystemBarSide(reservation.side),
              thickness: reservation.thickness,
              monitorIds: List<int>.unmodifiable(reservation.monitorIds),
            ),
        ],
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeCreateLocalWindow({
    required String appId,
    required String title,
    required Rect geometry,
  }) {
    final appIdBytes = utf8.encode(appId);
    final titleBytes = utf8.encode(title);
    if (appIdBytes.isEmpty ||
        appIdBytes.length > denialWireMaxLocalAppIdBytes ||
        titleBytes.isEmpty ||
        titleBytes.length > denialWireMaxLocalWindowTitleBytes ||
        appId.contains('\u0000') ||
        title.contains('\u0000') ||
        !_validWindowGeometry(geometry)) {
      return null;
    }
    return encodeWindowRequest(
      generated.WindowRequestKind.CreateLocalWindow,
      geometry: geometry,
      appId: appId,
      title: title,
    );
  }

  static generated.SystemBarSide _wireSystemBarSide(SystemBarSide side) =>
      switch (side) {
        SystemBarSide.left => generated.SystemBarSide.Left,
        SystemBarSide.right => generated.SystemBarSide.Right,
        SystemBarSide.top => generated.SystemBarSide.Top,
        SystemBarSide.bottom => generated.SystemBarSide.Bottom,
        SystemBarSide.hidden => generated.SystemBarSide.Hidden,
      };
}

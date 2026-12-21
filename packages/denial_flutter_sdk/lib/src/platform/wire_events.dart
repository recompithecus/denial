part of 'denial_wire.dart';

mixin _WireEvents on _WireState {
  Uint8List? encodeNotificationCommand(
    generated.DesktopNotificationCommandKind kind,
    int notificationId, {
    String? actionKey,
  }) {
    if (notificationId <= 0 || notificationId > 0xffffffff) {
      return null;
    }
    final invokesNamedAction =
        kind == generated.DesktopNotificationCommandKind.InvokeAction;
    if (invokesNamedAction) {
      if (actionKey == null ||
          actionKey.isEmpty ||
          !fitsUtf8ByteLimit(actionKey, denialWireMaxStringLength)) {
        return null;
      }
    } else if (actionKey != null && actionKey.isNotEmpty) {
      return null;
    }

    return _encodeEnvelope(
      generated.PayloadTypeId.DesktopNotificationCommand,
      generated.DesktopNotificationCommandObjectBuilder(
        kind: kind,
        notificationId: notificationId,
        actionKey: invokesNamedAction ? actionKey : null,
      ),
    );
  }

  Uint8List? encodeXEmbedTrayCommand(
    generated.XembedTrayCommandKind kind,
    int windowId,
    Offset position,
  ) {
    if (windowId <= 0 ||
        windowId > 0xffffffff ||
        !position.dx.isFinite ||
        !position.dy.isFinite) {
      return null;
    }
    final x = position.dx.round();
    final y = position.dy.round();
    if (x < -0x80000000 ||
        x > 0x7fffffff ||
        y < -0x80000000 ||
        y > 0x7fffffff) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.XEmbedTrayCommand,
      generated.XembedTrayCommandObjectBuilder(
        kind: kind,
        windowId: windowId,
        x: x,
        y: y,
      ),
    );
  }

  tray_model.XEmbedTrayEvent? decodeXEmbedTrayEvent(
    generated.XembedTrayEvent event,
  ) {
    if (event.windowId <= 0) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final kind = switch (event.kind) {
      generated.XembedTrayEventKind.Added =>
        tray_model.XEmbedTrayEventKind.added,
      generated.XembedTrayEventKind.Updated =>
        tray_model.XEmbedTrayEventKind.updated,
      generated.XembedTrayEventKind.Removed =>
        tray_model.XEmbedTrayEventKind.removed,
    };
    if (kind == tray_model.XEmbedTrayEventKind.removed) {
      if (event.icon != null) {
        rejectedStructuredMessages += 1;
        return null;
      }
      return tray_model.XEmbedTrayEvent(kind: kind, windowId: event.windowId);
    }
    final icon = event.icon;
    final rgba = icon?.rgba;
    if (icon == null ||
        icon.windowId != event.windowId ||
        icon.width <= 0 ||
        icon.height <= 0 ||
        icon.width > 512 ||
        icon.height > 512 ||
        (icon.title?.length ?? 0) > denialWireMaxStringLength ||
        rgba == null ||
        rgba.length != icon.width * icon.height * 4 ||
        rgba.length > denialWireMaxTrayIconBytes) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return tray_model.XEmbedTrayEvent(
      kind: kind,
      windowId: event.windowId,
      item: tray_model.SystemTrayItem(
        id: 'xembed:${event.windowId}',
        source: tray_model.SystemTrayItemSource.xEmbed,
        title: icon.title ?? 'X11 tray icon',
        status: tray_model.SystemTrayStatus.active,
        iconName: '',
        iconThemePath: '',
        iconPixmap: tray_model.SystemTrayIconPixmap(
          width: icon.width,
          height: icon.height,
          rgba: Uint8List.fromList(rgba),
        ),
        menuAvailable: true,
        primaryOpensMenu: false,
      ),
    );
  }

  DenialCursorState? decodeCursorState(generated.CursorState state) {
    final hotspot = state.hotspot;
    final shape = state.shape?.trim().toLowerCase() ?? '';
    final sourceLayers = state.surfaces ?? const <generated.SurfaceLayer>[];
    if (state.epoch <= 0 ||
        hotspot == null ||
        !hotspot.x.isFinite ||
        !hotspot.y.isFinite ||
        sourceLayers.length > denialWireMaxSurfaces) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final kind = switch (state.kind) {
      generated.CursorStateKind.Hidden => DenialCursorStateKind.hidden,
      generated.CursorStateKind.Named => DenialCursorStateKind.named,
      generated.CursorStateKind.Surface => DenialCursorStateKind.surface,
    };
    if ((kind == DenialCursorStateKind.named &&
            (shape.isEmpty || shape.length > denialWireMaxStringLength)) ||
        (kind != DenialCursorStateKind.named && shape.isNotEmpty) ||
        (kind != DenialCursorStateKind.surface && sourceLayers.isNotEmpty)) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final sourceDragLayers =
        state.dragSurfaces ?? const <generated.SurfaceLayer>[];
    if (sourceDragLayers.length > denialWireMaxSurfaces ||
        (!state.dragActive && sourceDragLayers.isNotEmpty)) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final identities = <int>{};
    List<DenialSurfaceLayer>? decodeTree(
      List<generated.SurfaceLayer> sourceLayers,
    ) {
      final layers = <DenialSurfaceLayer>[];
      final treeIdentities = <int>{};
      var lastCompositionOrder = -1;
      for (var index = 0; index < sourceLayers.length; index += 1) {
        final layer = _decodeSurfaceLayer(sourceLayers[index]);
        final isRoot = index == 0;
        if (!_validSurfaceLayer(layer) ||
            layer.transform > 7 ||
            layer.scale120 <= 0 ||
            !identities.add(layer.surfaceId) ||
            !treeIdentities.add(layer.surfaceId) ||
            layer.popupRootSurfaceId != 0 ||
            layer.compositionOrder < lastCompositionOrder ||
            (isRoot &&
                (layer.role != DenialSurfaceRole.root ||
                    layer.parentSurfaceId != 0)) ||
            (!isRoot &&
                (layer.role != DenialSurfaceRole.subsurface ||
                    layer.parentSurfaceId <= 0 ||
                    !treeIdentities.contains(layer.parentSurfaceId)))) {
          return null;
        }
        lastCompositionOrder = layer.compositionOrder;
        layers.add(layer);
      }
      return List<DenialSurfaceLayer>.unmodifiable(layers);
    }

    final layers = decodeTree(sourceLayers);
    final dragLayers = decodeTree(sourceDragLayers);
    if (layers == null || dragLayers == null) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return DenialCursorState(
      epoch: state.epoch,
      kind: kind,
      shape: shape,
      hotspot: Offset(hotspot.x, hotspot.y),
      surfaceLayers: layers,
      dragActive: state.dragActive,
      dragSurfaceLayers: dragLayers,
    );
  }

  DenialDecodedEnvelope? decodeStructured(ByteData? data) {
    if (data == null ||
        data.lengthInBytes < 12 ||
        data.lengthInBytes > denialWireMaxBytes) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final bytes = Uint8List.view(
      data.buffer,
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (data.getUint32(4, Endian.little) != _structuredPacketMagic) {
      rejectedStructuredMessages += 1;
      return null;
    }

    try {
      final envelope = generated.Envelope(bytes);
      final sequence = envelope.sequence;
      final payloadType = envelope.payloadType;
      final payload = envelope.payload;
      if (envelope.protocolVersion != denialWireVersion ||
          sequence <= 0 ||
          payloadType == null ||
          payloadType == generated.PayloadTypeId.NONE ||
          payload == null ||
          !_nativePayloadType(payloadType)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      return DenialDecodedEnvelope(
        sequence: sequence,
        requestId: envelope.requestId,
        payloadType: payloadType,
        payload: payload as Object,
      );
    } on Object {
      rejectedStructuredMessages += 1;
      return null;
    }
  }

  DenialWindowPlacementEvent? decodePlacement(ByteData? data) {
    if (data == null || data.lengthInBytes != _placementPacketBytes) {
      rejectedPlacementPackets += 1;
      return null;
    }

    try {
      if (!isDenialPlacementPacket(data) ||
          data.getUint16(4, Endian.little) != denialWireVersion ||
          data.getUint16(6, Endian.little) != 2 ||
          data.getUint32(8, Endian.little) != _placementPacketBytes ||
          data.getUint16(46, Endian.little) != 0) {
        rejectedPlacementPackets += 1;
        return null;
      }

      final sequence = data.getUint64(12, Endian.little);
      final windowId = data.getUint64(20, Endian.little);
      final monitorId = data.getInt64(28, Endian.little);
      final workspaceId = data.getInt64(36, Endian.little);
      final rawPhase = data.getUint8(44);
      final rawChange = data.getUint8(45);
      final x = data.getFloat64(48, Endian.little);
      final y = data.getFloat64(56, Endian.little);
      final width = data.getFloat64(64, Endian.little);
      final height = data.getFloat64(72, Endian.little);
      if (sequence <= _lastPlacementSequence ||
          windowId <= 0 ||
          monitorId < 0 ||
          workspaceId == -1 ||
          rawPhase > 2 ||
          rawChange > 2 ||
          !x.isFinite ||
          !y.isFinite ||
          !width.isFinite ||
          !height.isFinite ||
          width < 1.0 ||
          height < 1.0) {
        rejectedPlacementPackets += 1;
        return null;
      }
      _lastPlacementSequence = sequence;
      return DenialWindowPlacementEvent(
        sequence: sequence,
        windowId: windowId,
        contentRect: Rect.fromLTWH(x, y, width, height),
        monitorId: monitorId,
        workspaceId: workspaceId,
        phase: DenialWindowPlacementPhase.values[rawPhase],
        change: DenialWindowPlacementChange.values[rawChange],
      );
    } on Object {
      rejectedPlacementPackets += 1;
      return null;
    }
  }

  DenialDragIconUpdate? decodeDragIcon(ByteData? data) {
    if (data == null || data.lengthInBytes != _dragIconPacketBytes) {
      rejectedDragIconPackets += 1;
      return null;
    }

    try {
      if (!isDenialDragIconPacket(data) ||
          data.getUint16(4, Endian.little) != denialWireVersion ||
          data.getUint16(6, Endian.little) != 3 ||
          data.getUint32(8, Endian.little) != _dragIconPacketBytes ||
          data.getUint32(24, Endian.little) != 0 ||
          data.getUint32(60, Endian.little) != 0) {
        rejectedDragIconPackets += 1;
        return null;
      }

      final sequence = data.getUint64(12, Endian.little);
      final flags = data.getUint32(20, Endian.little);
      if (sequence <= _lastDragIconSequence || (flags & ~1) != 0) {
        rejectedDragIconPackets += 1;
        return null;
      }

      if ((flags & 1) == 0) {
        _lastDragIconSequence = sequence;
        return DenialDragIconUpdate(sequence: sequence, icon: null);
      }

      final surfaceId = data.getUint64(28, Endian.little);
      final textureId = data.getUint64(36, Endian.little);
      final width = data.getUint32(44, Endian.little);
      final height = data.getUint32(48, Endian.little);
      final transform = data.getUint32(52, Endian.little);
      final scale120 = data.getUint32(56, Endian.little);
      final offsetX = data.getFloat64(64, Endian.little);
      final offsetY = data.getFloat64(72, Endian.little);
      final surfaceWidth = data.getFloat64(80, Endian.little);
      final surfaceHeight = data.getFloat64(88, Endian.little);
      final sourceX = data.getFloat64(96, Endian.little);
      final sourceY = data.getFloat64(104, Endian.little);
      final sourceWidth = data.getFloat64(112, Endian.little);
      final sourceHeight = data.getFloat64(120, Endian.little);
      if (surfaceId <= 0 ||
          textureId <= 0 ||
          textureId > 0x7fffffffffffffff ||
          width <= 0 ||
          height <= 0 ||
          transform > 7 ||
          scale120 <= 0 ||
          !offsetX.isFinite ||
          !offsetY.isFinite ||
          !surfaceWidth.isFinite ||
          !surfaceHeight.isFinite ||
          !sourceX.isFinite ||
          !sourceY.isFinite ||
          !sourceWidth.isFinite ||
          !sourceHeight.isFinite ||
          surfaceWidth <= 0 ||
          surfaceHeight <= 0 ||
          sourceX < 0 ||
          sourceY < 0 ||
          sourceWidth <= 0 ||
          sourceHeight <= 0 ||
          sourceX + sourceWidth > width ||
          sourceY + sourceHeight > height) {
        rejectedDragIconPackets += 1;
        return null;
      }

      _lastDragIconSequence = sequence;
      final layer = DenialSurfaceLayer(
        surfaceId: surfaceId,
        parentSurfaceId: 0,
        popupRootSurfaceId: 0,
        role: DenialSurfaceRole.root,
        textureId: textureId,
        width: width,
        height: height,
        surfaceX: 0,
        surfaceY: 0,
        surfaceWidth: surfaceWidth,
        surfaceHeight: surfaceHeight,
        textureSourceX: sourceX,
        textureSourceY: sourceY,
        textureSourceWidth: sourceWidth,
        textureSourceHeight: sourceHeight,
        transform: transform,
        scale120: scale120,
        compositionOrder: 0,
      );
      return DenialDragIconUpdate(
        sequence: sequence,
        icon: DenialDragIcon(
          sequence: sequence,
          surfaceId: surfaceId,
          offset: Offset(offsetX, offsetY),
          size: Size(surfaceWidth, surfaceHeight),
          layer: layer,
        ),
      );
    } on Object {
      rejectedDragIconPackets += 1;
      return null;
    }
  }

  model.DesktopNotificationEvent? decodeNotificationEvent(
    generated.DesktopNotificationEvent event,
  ) {
    if (event.notificationId <= 0) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final kind = switch (event.kind) {
      generated.DesktopNotificationEventKind.Added =>
        model.DesktopNotificationEventKind.added,
      generated.DesktopNotificationEventKind.Replaced =>
        model.DesktopNotificationEventKind.replaced,
      generated.DesktopNotificationEventKind.Closed =>
        model.DesktopNotificationEventKind.closed,
    };
    if (kind == model.DesktopNotificationEventKind.closed) {
      if (event.closeReason < 1 || event.closeReason > 4) {
        rejectedStructuredMessages += 1;
        return null;
      }
      return model.DesktopNotificationEvent(
        kind: kind,
        notificationId: event.notificationId,
        closeReason: event.closeReason,
      );
    }

    final source = event.notification;
    if (source == null || source.id != event.notificationId) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final sender = source.sender ?? '';
    final appName = source.appName ?? '';
    final appIcon = source.appIcon ?? '';
    final summary = source.summary ?? '';
    final body = source.body ?? '';
    final category = source.category ?? '';
    final desktopEntry = source.desktopEntry ?? '';
    final imagePath = source.imagePath ?? '';
    final soundName = source.soundName ?? '';
    final soundFile = source.soundFile ?? '';
    final groupKey = source.groupKey ?? '';
    final sourceMessages =
        source.messages ?? const <generated.DesktopNotificationMessage>[];
    final sourceActions =
        source.actions ?? const <generated.DesktopNotificationAction>[];
    if (sender.length > denialWireMaxStringLength ||
        appName.length > denialWireMaxStringLength ||
        appIcon.length > denialWireMaxStringLength ||
        summary.length > denialWireMaxStringLength ||
        body.length > denialWireMaxStringLength ||
        category.length > denialWireMaxStringLength ||
        desktopEntry.length > denialWireMaxStringLength ||
        imagePath.length > denialWireMaxStringLength ||
        soundName.length > denialWireMaxStringLength ||
        soundFile.length > denialWireMaxStringLength ||
        groupKey.length > denialWireMaxStringLength ||
        sourceActions.length > denialWireMaxNotificationActions ||
        sourceMessages.length > denialWireMaxNotificationMessages) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final actions = <model.DesktopNotificationAction>[];
    for (final action in sourceActions) {
      final key = action.key ?? '';
      final label = action.label ?? '';
      if (key.length > denialWireMaxStringLength ||
          label.length > denialWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      actions.add(model.DesktopNotificationAction(key: key, label: label));
    }

    final messages = <model.DesktopNotificationMessage>[];
    for (final message in sourceMessages) {
      final sender = message.sender ?? '';
      final text = message.text ?? '';
      if (sender.length > denialWireMaxStringLength ||
          text.length > denialWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      messages.add(
        model.DesktopNotificationMessage(sender: sender, text: text),
      );
    }

    model.DesktopNotificationImageData? image;
    final sourceImage = source.imageData;
    if (sourceImage != null) {
      final data = sourceImage.data ?? const <int>[];
      final expectedChannels = sourceImage.hasAlpha ? 4 : 3;
      final requiredBytes = sourceImage.rowStride * sourceImage.height;
      if (sourceImage.width <= 0 ||
          sourceImage.height <= 0 ||
          sourceImage.width > 4096 ||
          sourceImage.height > 4096 ||
          sourceImage.bitsPerSample != 8 ||
          sourceImage.channels != expectedChannels ||
          sourceImage.rowStride < sourceImage.width * sourceImage.channels ||
          requiredBytes <= 0 ||
          requiredBytes > denialWireMaxNotificationImageBytes ||
          data.length != requiredBytes) {
        rejectedStructuredMessages += 1;
        return null;
      }
      image = model.DesktopNotificationImageData(
        width: sourceImage.width,
        height: sourceImage.height,
        rowStride: sourceImage.rowStride,
        hasAlpha: sourceImage.hasAlpha,
        bitsPerSample: sourceImage.bitsPerSample,
        channels: sourceImage.channels,
        data: Uint8List.fromList(data),
      );
    }

    return model.DesktopNotificationEvent(
      kind: kind,
      notificationId: event.notificationId,
      closeReason: 0,
      notification: model.DesktopNotification(
        id: source.id,
        sender: sender,
        appName: appName,
        appIcon: appIcon,
        summary: summary,
        body: body,
        actions: List<model.DesktopNotificationAction>.unmodifiable(actions),
        urgency: switch (source.urgency) {
          generated.DesktopNotificationUrgency.Low =>
            model.DesktopNotificationUrgency.low,
          generated.DesktopNotificationUrgency.Normal =>
            model.DesktopNotificationUrgency.normal,
          generated.DesktopNotificationUrgency.Critical =>
            model.DesktopNotificationUrgency.critical,
        },
        category: category,
        desktopEntry: desktopEntry,
        imagePath: imagePath,
        imageData: image,
        resident: source.resident,
        transient: source.transient,
        suppressSound: source.suppressSound,
        actionIcons: source.actionIcons,
        soundName: soundName,
        soundFile: soundFile,
        x: source.x,
        y: source.y,
        hasPosition: source.hasPosition,
        progress: source.progress,
        hasProgress: source.hasProgress,
        expireTimeoutMs: source.expireTimeoutMs,
        alert: source.alert,
        groupKey: groupKey,
        groupSummary: source.groupSummary,
        timeMs: source.timeMs,
        messages: List<model.DesktopNotificationMessage>.unmodifiable(messages),
        clearable: source.clearable,
      ),
    );
  }
}

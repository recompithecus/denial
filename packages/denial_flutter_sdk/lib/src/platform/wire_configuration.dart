part of 'denial_wire.dart';

mixin _WireConfiguration on _WireState {
  Uint8List encodeKeyboardText(String text) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.Text,
        text: text,
      ),
    );
  }

  Uint8List encodeKeyboardReplace(String replaced, String text) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.Replace,
        replaced: replaced,
        text: text,
      ),
    );
  }

  /// [touchX] and [touchY] hold one offset per character of [word], in key
  /// pitches from the key's center (NaN when unknown), or are both empty.
  Uint8List encodeTextPredictionRequest({
    required int serial,
    required String word,
    required List<double> touchX,
    required List<double> touchY,
    required bool manualCapital,
  }) {
    return _encodeEnvelope(
      generated.PayloadTypeId.TextPredictionRequest,
      generated.TextPredictionRequestObjectBuilder(
        serial: serial,
        word: word,
        touchX: touchX,
        touchY: touchY,
        manualCapital: manualCapital,
      ),
    );
  }

  /// A swipe across the letters: one sample per entry, [x] in letter
  /// pitches right of the center of the top letter row's first key, [y] in
  /// row pitches below it, [milliseconds] since the finger landed.
  Uint8List encodeSwipePredictionRequest({
    required int serial,
    required List<double> x,
    required List<double> y,
    required List<int> milliseconds,
  }) {
    return _encodeEnvelope(
      generated.PayloadTypeId.TextPredictionRequest,
      generated.TextPredictionRequestObjectBuilder(
        serial: serial,
        word: '',
        swipeX: x,
        swipeY: y,
        swipeMs: milliseconds,
      ),
    );
  }

  Uint8List encodeKeyboardPanelDismissal(int activationSerial) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.DismissPanel,
        activationSerial: activationSerial,
      ),
    );
  }

  Uint8List encodeNextKeyboardLayout() {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.NextLayout,
      ),
    );
  }

  Uint8List encodeKeyboardPanelMotion(int height, Duration duration) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.PanelMotion,
        panelHeight: height,
        panelDurationMs: duration.inMilliseconds,
      ),
    );
  }

  Uint8List encodeKeyboardKey(
    String key, {
    bool ctrl = false,
    DenialKeyboardKeyPhase phase = DenialKeyboardKeyPhase.tap,
  }) {
    final phaseFlag = switch (phase) {
      DenialKeyboardKeyPhase.tap => 0,
      DenialKeyboardKeyPhase.pressed => _keyboardPressed,
      DenialKeyboardKeyPhase.released => _keyboardReleased,
    };
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.Key,
        key: key,
        flags: (ctrl ? _keyboardCtrl : 0) | phaseFlag,
      ),
    );
  }

  Uint8List encodeSettingsRead(
    generated.SettingsRequestKind kind, {
    required int requestId,
  }) {
    if (requestId <= 0 ||
        (kind != generated.SettingsRequestKind.ReadDocument &&
            kind != generated.SettingsRequestKind.ReadKeyboard &&
            kind != generated.SettingsRequestKind.ReadInputDevices)) {
      throw ArgumentError('invalid settings read request');
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(kind: kind),
      requestId: requestId,
    );
  }

  Uint8List? encodeSettingsDocumentWrite({
    required int requestId,
    required int expectedRevision,
    required String document,
  }) {
    final bytes = utf8.encode(document);
    if (requestId <= 0 ||
        expectedRevision <= 0 ||
        bytes.isEmpty ||
        bytes.length > denialWireMaxSettingsDocumentBytes ||
        bytes.contains(0)) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.WriteDocument,
        expectedRevision: expectedRevision,
        document: document,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeKeyboardConfiguration({
    required int requestId,
    required DenialKeyboardConfiguration configuration,
  }) {
    if (requestId <= 0 ||
        configuration.revision <= 0 ||
        configuration.layouts.isEmpty ||
        configuration.layouts.length > 8 ||
        configuration.options.length > 32 ||
        configuration.repeatDelayMs < 100 ||
        configuration.repeatDelayMs > 5000 ||
        configuration.repeatRateHz < 0 ||
        configuration.repeatRateHz > 100) {
      return null;
    }
    final layouts = <generated.KeyboardLayoutObjectBuilder>[];
    for (final layout in configuration.layouts) {
      if (!_validXkbName(layout.layout, emptyAllowed: false) ||
          !_validXkbName(layout.variant, emptyAllowed: true)) {
        return null;
      }
      layouts.add(
        generated.KeyboardLayoutObjectBuilder(
          layout: layout.layout,
          variant: layout.variant,
        ),
      );
    }
    if (configuration.options.any((option) => !_validXkbOption(option)) ||
        configuration.options.toSet().length != configuration.options.length) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ConfigureKeyboard,
        expectedRevision: configuration.revision,
        keyboard: generated.KeyboardConfigurationObjectBuilder(
          layouts: layouts,
          options: configuration.options,
          repeatDelayMs: configuration.repeatDelayMs,
          repeatRateHz: configuration.repeatRateHz,
          activeLayout: 0,
        ),
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeTouchpadConfiguration({
    required int requestId,
    required DenialInputDeviceCapabilities capabilities,
  }) {
    if (requestId <= 0 ||
        capabilities.revision <= 0 ||
        !capabilities.scrollSpeedFactor.isFinite ||
        capabilities.scrollSpeedFactor < touchpadScrollSpeedFactorMinimum ||
        capabilities.scrollSpeedFactor > touchpadScrollSpeedFactorMaximum ||
        !capabilities.scrollingLayoutSwipeSpeedFactor.isFinite ||
        capabilities.scrollingLayoutSwipeSpeedFactor <
            touchpadScrollingLayoutSwipeSpeedFactorMinimum ||
        capabilities.scrollingLayoutSwipeSpeedFactor >
            touchpadScrollingLayoutSwipeSpeedFactorMaximum) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ConfigureTouchpad,
        expectedRevision: capabilities.revision,
        touchpad: generated.TouchpadConfigurationObjectBuilder(
          tapToClickEnabled: capabilities.tapToClickEnabled,
          naturalScrollEnabled: capabilities.naturalScrollEnabled,
          scrollSpeedFactor: capabilities.scrollSpeedFactor,
          scrollingLayoutSwipeSpeedFactor:
              capabilities.scrollingLayoutSwipeSpeedFactor,
        ),
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeMouseConfiguration({
    required int requestId,
    required DenialInputDeviceCapabilities capabilities,
  }) {
    if (requestId <= 0 ||
        capabilities.revision <= 0 ||
        !capabilities.mouseSpeed.isFinite ||
        capabilities.mouseSpeed < mouseSpeedMinimum ||
        capabilities.mouseSpeed > mouseSpeedMaximum) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ConfigureMouse,
        expectedRevision: capabilities.revision,
        mouse: generated.MouseConfigurationObjectBuilder(
          speed: capabilities.mouseSpeed,
          accelerationEnabled: capabilities.mouseAccelerationEnabled,
          naturalScrollEnabled: capabilities.mouseNaturalScrollEnabled,
        ),
      ),
      requestId: requestId,
    );
  }

  Uint8List encodeShortcutRead({required int requestId}) {
    if (requestId <= 0) {
      throw ArgumentError('invalid shortcut read request');
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ReadShortcuts,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeShortcutValidation({
    required int requestId,
    required DenialShortcutBinding shortcut,
    String? existingShortcut,
  }) {
    if (requestId <= 0 ||
        !_validShortcutBindingWire(shortcut, emptyShortcutAllowed: true) ||
        (existingShortcut != null &&
            !_validShortcutWireString(existingShortcut))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ValidateShortcut,
        shortcut: _shortcutBindingBuilder(shortcut),
        existingShortcut: existingShortcut,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeShortcutMutation({
    required generated.SettingsRequestKind kind,
    required int requestId,
    required int expectedRevision,
    DenialShortcutBinding? shortcut,
    String? existingShortcut,
  }) {
    final shapeIsValid = switch (kind) {
      generated.SettingsRequestKind.AddShortcut =>
        shortcut != null && existingShortcut == null,
      generated.SettingsRequestKind.UpdateShortcut =>
        shortcut != null && existingShortcut != null,
      generated.SettingsRequestKind.RemoveShortcut =>
        shortcut == null && existingShortcut != null,
      generated.SettingsRequestKind.RestoreShortcuts =>
        shortcut == null && existingShortcut == null,
      _ => false,
    };
    if (!shapeIsValid ||
        requestId <= 0 ||
        expectedRevision <= 0 ||
        (shortcut != null &&
            !_validShortcutBindingWire(shortcut, emptyShortcutAllowed: true)) ||
        (existingShortcut != null &&
            !_validShortcutWireString(existingShortcut))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: kind,
        expectedRevision: expectedRevision,
        shortcut: shortcut == null ? null : _shortcutBindingBuilder(shortcut),
        existingShortcut: existingShortcut,
      ),
      requestId: requestId,
    );
  }

  DenialInputDeviceCapabilities? decodeInputDeviceCapabilities(
    generated.SettingsResponse response,
  ) {
    final inputDevices = response.inputDevices;
    final touchpad = inputDevices?.touchpad;
    final mouse = inputDevices?.mouse;
    final scrollSpeedFactor = touchpad?.scrollSpeedFactor;
    final scrollingLayoutSwipeSpeedFactor =
        touchpad?.scrollingLayoutSwipeSpeedFactor;
    final mouseSpeed = mouse?.speed;
    if (!response.success ||
        response.kind != generated.SettingsResponseKind.InputDevices ||
        response.revision <= 0 ||
        inputDevices == null ||
        touchpad == null ||
        mouse == null ||
        scrollSpeedFactor == null ||
        scrollingLayoutSwipeSpeedFactor == null ||
        mouseSpeed == null ||
        !scrollSpeedFactor.isFinite ||
        scrollSpeedFactor < touchpadScrollSpeedFactorMinimum ||
        scrollSpeedFactor > touchpadScrollSpeedFactorMaximum ||
        !scrollingLayoutSwipeSpeedFactor.isFinite ||
        scrollingLayoutSwipeSpeedFactor <
            touchpadScrollingLayoutSwipeSpeedFactorMinimum ||
        scrollingLayoutSwipeSpeedFactor >
            touchpadScrollingLayoutSwipeSpeedFactorMaximum ||
        !mouseSpeed.isFinite ||
        mouseSpeed < mouseSpeedMinimum ||
        mouseSpeed > mouseSpeedMaximum) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return DenialInputDeviceCapabilities(
      revision: response.revision,
      hasMouse: inputDevices.hasMouse,
      mouseSpeed: mouseSpeed,
      mouseAccelerationEnabled: mouse.accelerationEnabled,
      mouseNaturalScrollEnabled: mouse.naturalScrollEnabled,
      hasTouchpad: inputDevices.hasTouchpad,
      tapToClickEnabled: touchpad.tapToClickEnabled,
      naturalScrollEnabled: touchpad.naturalScrollEnabled,
      scrollSpeedFactor: scrollSpeedFactor,
      scrollingLayoutSwipeSpeedFactor: scrollingLayoutSwipeSpeedFactor,
    );
  }

  DenialKeyboardConfiguration? decodeKeyboardConfiguration(
    generated.SettingsResponse response,
  ) {
    final keyboard = response.keyboard;
    final sourceLayouts = keyboard?.layouts;
    final sourceOptions = keyboard?.options;
    if (response.kind != generated.SettingsResponseKind.Keyboard ||
        response.revision <= 0 ||
        keyboard == null ||
        sourceLayouts == null ||
        sourceLayouts.isEmpty ||
        sourceLayouts.length > 8 ||
        sourceOptions == null ||
        sourceOptions.length > 32 ||
        keyboard.activeLayout < 0 ||
        keyboard.activeLayout >= sourceLayouts.length ||
        keyboard.repeatDelayMs < 100 ||
        keyboard.repeatDelayMs > 5000 ||
        keyboard.repeatRateHz < 0 ||
        keyboard.repeatRateHz > 100) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final layouts = <DenialKeyboardLayout>[];
    for (final source in sourceLayouts) {
      final layout = source.layout ?? '';
      final variant = source.variant ?? '';
      final displayName = source.displayName ?? '';
      if (!_validXkbName(layout, emptyAllowed: false) ||
          !_validXkbName(variant, emptyAllowed: true) ||
          !fitsUtf8ByteLimit(displayName, denialWireMaxStringLength)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      layouts.add(
        DenialKeyboardLayout(
          layout: layout,
          variant: variant,
          displayName: displayName,
        ),
      );
    }
    if (sourceOptions.any((option) => !_validXkbOption(option)) ||
        sourceOptions.toSet().length != sourceOptions.length) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return DenialKeyboardConfiguration(
      revision: response.revision,
      layouts: List<DenialKeyboardLayout>.unmodifiable(layouts),
      options: List<String>.unmodifiable(sourceOptions),
      repeatDelayMs: keyboard.repeatDelayMs,
      repeatRateHz: keyboard.repeatRateHz,
      activeLayout: keyboard.activeLayout,
    );
  }

  DenialShortcutConfiguration? decodeShortcutConfiguration(
    generated.SettingsResponse response,
  ) {
    final configuration = response.shortcuts;
    final sourceShortcuts = configuration?.shortcuts;
    final sourceActions = configuration?.supportedActions;
    final sourceInputs = configuration?.supportedInputs;
    if (response.kind != generated.SettingsResponseKind.Shortcuts ||
        response.revision <= 0 ||
        configuration == null ||
        sourceShortcuts == null ||
        sourceShortcuts.length > _maxShortcutBindings ||
        sourceActions == null ||
        sourceActions.isEmpty ||
        sourceActions.length > DenialShortcutAction.values.length ||
        sourceInputs == null ||
        sourceInputs.length > _maxShortcutInputs) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final shortcuts = <DenialShortcutBinding>[];
    final shortcutIdentities = <String>{};
    for (final source in sourceShortcuts) {
      final binding = _decodeShortcutBinding(source);
      if (binding == null || !shortcutIdentities.add(binding.shortcut)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      shortcuts.add(binding);
    }

    final actions = sourceActions.map(_shortcutActionFromWire).toList();
    if (actions.toSet().length != actions.length) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final inputs = <DenialShortcutInput>[];
    final inputIdentities = <String>{};
    for (final source in sourceInputs) {
      final canonical = source.canonical;
      final aliases = source.aliases;
      if (canonical == null ||
          !_validShortcutWireString(canonical) ||
          aliases == null ||
          aliases.any((alias) => !_validShortcutWireString(alias)) ||
          aliases.toSet().length != aliases.length ||
          !inputIdentities.add(canonical)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      inputs.add(
        DenialShortcutInput(
          canonical: canonical,
          kind: _shortcutInputKindFromWire(source.kind),
          category: _shortcutInputCategoryFromWire(source.category),
          aliases: aliases,
        ),
      );
    }

    return DenialShortcutConfiguration(
      revision: response.revision,
      shortcuts: shortcuts,
      supportedActions: actions,
      actionGeneration: configuration.actionGeneration,
      pluginActions:
          (jsonDecode(configuration.pluginActionsJson ?? '[]') as List)
              .map(
                (a) => PluginActionDescriptor.fromJson(
                  (a as Map).cast<String, Object?>(),
                ),
              )
              .toList(),
      supportedInputs: inputs,
    );
  }

  DenialShortcutValidation? decodeShortcutValidation(
    generated.SettingsResponse response,
  ) {
    final validation = response.shortcutValidation;
    if (!response.success ||
        response.kind != generated.SettingsResponseKind.ShortcutValidation ||
        response.revision <= 0 ||
        validation == null) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final canonical = validation.canonical;
    final conflict = validation.conflict == null
        ? null
        : _decodeShortcutBinding(validation.conflict!);
    final error = validation.error;
    final kind = switch (validation.kind) {
      generated.ShortcutValidationKind.Valid =>
        DenialShortcutValidationKind.valid,
      generated.ShortcutValidationKind.Conflict =>
        DenialShortcutValidationKind.conflict,
      generated.ShortcutValidationKind.Invalid =>
        DenialShortcutValidationKind.invalid,
    };
    final shapeIsValid = switch (kind) {
      DenialShortcutValidationKind.valid =>
        canonical != null && conflict == null && error == null,
      DenialShortcutValidationKind.conflict =>
        canonical != null && conflict != null && error == null,
      DenialShortcutValidationKind.invalid =>
        canonical == null &&
            conflict == null &&
            error != null &&
            _validShortcutWireString(error),
    };
    if (!shapeIsValid ||
        (canonical != null && !_validShortcutWireString(canonical))) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return DenialShortcutValidation(
      revision: response.revision,
      kind: kind,
      canonical: canonical,
      conflict: conflict,
      error: error,
    );
  }
}

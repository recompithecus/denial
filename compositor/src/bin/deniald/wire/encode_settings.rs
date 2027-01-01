//! Settings and shortcut responses: the native-to-Flutter half of the
//! settings document, keyboard, input-device and shortcut requests.

use super::*;

impl WireBridge {
    pub fn encode_settings_document_response(
        &mut self,
        request_id: u64,
        revision: u64,
        document: Option<&str>,
        error: Option<&str>,
    ) -> Result<&[u8], WireError> {
        // A zero request id is the native-to-Flutter settings notification,
        // matching the unsolicited display, keyboard, and input updates.
        // Requested responses still carry their original non-zero id.
        if revision == 0 {
            return Err(WireError::RequestId);
        }
        if document.is_some_and(|document| document.len() > MAX_SETTINGS_DOCUMENT_BYTES)
            || error.is_some_and(|error| error.len() > MAX_STRING_BYTES)
        {
            return Err(WireError::Size(
                document.map_or_else(|| error.map_or(0, str::len), str::len),
            ));
        }
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        encode_settings_response(
            &mut self.outbound_builder,
            sequence,
            request_id,
            revision,
            SettingsPayload::Document(document),
            error,
        )?;
        Ok(self.outbound_builder.finished_data())
    }

    pub fn encode_input_device_capabilities_response(
        &mut self,
        request_id: u64,
        revision: u64,
        devices: InputDeviceSettings<'_>,
        error: Option<&str>,
    ) -> Result<&[u8], WireError> {
        let InputDeviceSettings {
            has_touchpad,
            touchpad,
            has_mouse,
            mouse,
        } = devices;
        if revision == 0 || error.is_some_and(|error| error.len() > MAX_STRING_BYTES) {
            return Err(WireError::Identity);
        }
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        let touchpad = fb::TouchpadConfiguration::create(
            &mut self.outbound_builder,
            &fb::TouchpadConfigurationArgs {
                tap_to_click_enabled: touchpad.tap_to_click_enabled,
                natural_scroll_enabled: touchpad.natural_scroll_enabled,
                scroll_speed_factor: touchpad.scroll_speed_factor,
                scrolling_layout_swipe_speed_factor: touchpad.scrolling_layout_swipe_speed_factor,
            },
        );
        let mouse = fb::MouseConfiguration::create(
            &mut self.outbound_builder,
            &fb::MouseConfigurationArgs {
                speed: mouse.speed,
                acceleration_enabled: mouse.acceleration_enabled,
                natural_scroll_enabled: mouse.natural_scroll_enabled,
            },
        );
        let input_devices = fb::InputDeviceCapabilities::create(
            &mut self.outbound_builder,
            &fb::InputDeviceCapabilitiesArgs {
                has_touchpad,
                touchpad: Some(touchpad),
                has_mouse,
                mouse: Some(mouse),
            },
        );
        let error = error.map(|error| self.outbound_builder.create_string(error));
        let response = fb::SettingsResponse::create(
            &mut self.outbound_builder,
            &fb::SettingsResponseArgs {
                kind: fb::SettingsResponseKind::InputDevices,
                success: error.is_none(),
                revision,
                error,
                input_devices: Some(input_devices),
                ..Default::default()
            },
        );
        let envelope = fb::Envelope::create(
            &mut self.outbound_builder,
            &fb::EnvelopeArgs {
                protocol_version: PROTOCOL_VERSION,
                sequence,
                request_id,
                payload_type: fb::Payload::SettingsResponse,
                payload: Some(response.as_union_value()),
            },
        );
        fb::finish_envelope_buffer(&mut self.outbound_builder, envelope);
        validate_finished_message(&self.outbound_builder)?;
        Ok(self.outbound_builder.finished_data())
    }

    pub fn encode_keyboard_settings_response(
        &mut self,
        request_id: u64,
        revision: u64,
        keyboard: &KeyboardSettings,
        display_names: &[String],
        active_layout: usize,
        error: Option<&str>,
    ) -> Result<&[u8], WireError> {
        if revision == 0 || active_layout >= keyboard.layouts.len() {
            return Err(WireError::Identity);
        }
        if display_names.len() != keyboard.layouts.len()
            || error.is_some_and(|error| error.len() > MAX_STRING_BYTES)
        {
            return Err(WireError::Count);
        }
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        encode_settings_response(
            &mut self.outbound_builder,
            sequence,
            request_id,
            revision,
            SettingsPayload::Keyboard {
                keyboard,
                display_names,
                active_layout,
            },
            error,
        )?;
        Ok(self.outbound_builder.finished_data())
    }

    pub fn encode_shortcut_configuration_response(
        &mut self,
        request_id: u64,
        revision: u64,
        shortcuts: &[ShortcutBinding],
        supported_inputs: &[ShortcutInputDefinition],
        plugin_actions: &crate::plugin_actions::ActionCatalog,
        error: Option<&str>,
    ) -> Result<&[u8], WireError> {
        if request_id == 0 || revision == 0 || shortcuts.len() > MAX_SHORTCUTS {
            return Err(WireError::Identity);
        }
        if supported_inputs.len() > MAX_SHORTCUT_INPUTS
            || error.is_some_and(|error| error.len() > MAX_STRING_BYTES)
        {
            return Err(WireError::Count);
        }
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        encode_settings_response(
            &mut self.outbound_builder,
            sequence,
            request_id,
            revision,
            SettingsPayload::Shortcuts {
                bindings: shortcuts,
                inputs: supported_inputs,
                plugin_actions,
            },
            error,
        )?;
        Ok(self.outbound_builder.finished_data())
    }

    pub fn encode_shortcut_validation_response(
        &mut self,
        request_id: u64,
        revision: u64,
        validation: &ShortcutValidation,
    ) -> Result<&[u8], WireError> {
        if request_id == 0 || revision == 0 {
            return Err(WireError::RequestId);
        }
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        encode_settings_response(
            &mut self.outbound_builder,
            sequence,
            request_id,
            revision,
            SettingsPayload::ShortcutValidation(validation),
            None,
        )?;
        Ok(self.outbound_builder.finished_data())
    }
}

/// The one section a settings response carries; it also names the kind.
enum SettingsPayload<'a> {
    Document(Option<&'a str>),
    Keyboard {
        keyboard: &'a KeyboardSettings,
        display_names: &'a [String],
        active_layout: usize,
    },
    Shortcuts {
        bindings: &'a [ShortcutBinding],
        inputs: &'a [ShortcutInputDefinition],
        plugin_actions: &'a crate::plugin_actions::ActionCatalog,
    },
    ShortcutValidation(&'a ShortcutValidation),
}

fn encode_settings_response(
    builder: &mut FlatBufferBuilder<'_>,
    sequence: u64,
    request_id: u64,
    revision: u64,
    payload: SettingsPayload<'_>,
    error: Option<&str>,
) -> Result<(), WireError> {
    let (kind, document, keyboard, shortcut_configuration, shortcut_validation) = match payload {
        SettingsPayload::Document(document) => (
            fb::SettingsResponseKind::Document,
            document,
            None,
            None,
            None,
        ),
        SettingsPayload::Keyboard {
            keyboard,
            display_names,
            active_layout,
        } => (
            fb::SettingsResponseKind::Keyboard,
            None,
            Some((keyboard, display_names, active_layout)),
            None,
            None,
        ),
        SettingsPayload::Shortcuts {
            bindings,
            inputs,
            plugin_actions,
        } => (
            fb::SettingsResponseKind::Shortcuts,
            None,
            None,
            Some((bindings, inputs, plugin_actions)),
            None,
        ),
        SettingsPayload::ShortcutValidation(validation) => (
            fb::SettingsResponseKind::ShortcutValidation,
            None,
            None,
            None,
            Some(validation),
        ),
    };
    let document = document.map(|document| builder.create_string(document));
    let error = error.map(|error| builder.create_string(error));
    let keyboard = keyboard.map(|(keyboard, display_names, active_layout)| {
        let mut layouts = Vec::with_capacity(keyboard.layouts.len());
        for (layout, display_name) in keyboard.layouts.iter().zip(display_names) {
            let name = builder.create_string(&layout.layout);
            let variant = builder.create_string(&layout.variant);
            let display_name = builder.create_string(display_name);
            layouts.push(fb::KeyboardLayout::create(
                builder,
                &fb::KeyboardLayoutArgs {
                    layout: Some(name),
                    variant: Some(variant),
                    display_name: Some(display_name),
                },
            ));
        }
        let layouts = builder.create_vector(&layouts);
        let options = keyboard
            .options
            .iter()
            .map(|option| builder.create_string(option))
            .collect::<Vec<_>>();
        let options = builder.create_vector(&options);
        fb::KeyboardConfiguration::create(
            builder,
            &fb::KeyboardConfigurationArgs {
                layouts: Some(layouts),
                options: Some(options),
                repeat_delay_ms: keyboard.repeat_delay_ms,
                repeat_rate_hz: keyboard.repeat_rate_hz,
                active_layout: u32::try_from(active_layout).unwrap_or(u32::MAX),
            },
        )
    });
    let shortcuts = shortcut_configuration.map(|(bindings, inputs, plugin_actions)| {
        let bindings = bindings
            .iter()
            .map(|binding| encode_shortcut_binding(builder, binding))
            .collect::<Vec<_>>();
        let bindings = builder.create_vector(&bindings);
        let actions = ShortcutAction::ALL
            .into_iter()
            .filter(|a| *a != ShortcutAction::OpenApplications)
            .map(shortcut_action_to_wire)
            .collect::<Vec<_>>();
        let actions = builder.create_vector(&actions);
        let inputs = inputs
            .iter()
            .map(|input| {
                let canonical = builder.create_string(&input.canonical);
                let aliases = input
                    .aliases
                    .iter()
                    .map(|alias| builder.create_string(alias))
                    .collect::<Vec<_>>();
                let aliases = builder.create_vector(&aliases);
                fb::ShortcutInput::create(
                    builder,
                    &fb::ShortcutInputArgs {
                        canonical: Some(canonical),
                        kind: shortcut_input_kind_to_wire(input.kind),
                        category: shortcut_input_category_to_wire(input.category),
                        aliases: Some(aliases),
                    },
                )
            })
            .collect::<Vec<_>>();
        let inputs = builder.create_vector(&inputs);
        let plugin_actions_json = builder.create_string(
            &serde_json::to_string(&plugin_actions.actions).expect("action descriptors"),
        );
        fb::ShortcutConfiguration::create(
            builder,
            &fb::ShortcutConfigurationArgs {
                shortcuts: Some(bindings),
                supported_actions: Some(actions),
                supported_inputs: Some(inputs),
                plugin_actions_json: Some(plugin_actions_json),
                action_generation: plugin_actions.generation,
            },
        )
    });
    let shortcut_validation = shortcut_validation.map(|validation| {
        let (kind, canonical, conflict, validation_error) = match validation {
            ShortcutValidation::Valid { canonical } => (
                fb::ShortcutValidationKind::Valid,
                Some(canonical.as_str()),
                None,
                None,
            ),
            ShortcutValidation::Conflict { canonical, binding } => (
                fb::ShortcutValidationKind::Conflict,
                Some(canonical.as_str()),
                Some(binding),
                None,
            ),
            ShortcutValidation::Invalid { error } => (
                fb::ShortcutValidationKind::Invalid,
                None,
                None,
                Some(error.as_str()),
            ),
        };
        let canonical = canonical.map(|canonical| builder.create_string(canonical));
        let conflict = conflict.map(|binding| encode_shortcut_binding(builder, binding));
        let validation_error = validation_error.map(|error| builder.create_string(error));
        fb::ShortcutValidation::create(
            builder,
            &fb::ShortcutValidationArgs {
                kind,
                canonical,
                conflict,
                error: validation_error,
            },
        )
    });
    let response = fb::SettingsResponse::create(
        builder,
        &fb::SettingsResponseArgs {
            kind,
            success: error.is_none(),
            revision,
            document,
            keyboard,
            error,
            shortcuts,
            shortcut_validation,
            input_devices: None,
        },
    );
    let envelope = fb::Envelope::create(
        builder,
        &fb::EnvelopeArgs {
            protocol_version: PROTOCOL_VERSION,
            sequence,
            request_id,
            payload_type: fb::Payload::SettingsResponse,
            payload: Some(response.as_union_value()),
        },
    );
    fb::finish_envelope_buffer(builder, envelope);
    validate_finished_message(builder)
}

fn encode_shortcut_binding<'a>(
    builder: &mut FlatBufferBuilder<'a>,
    binding: &ShortcutBinding,
) -> WIPOffset<fb::ShortcutBinding<'a>> {
    let shortcut = builder.create_string(&binding.shortcut);
    let (target_type, target) = match &binding.target {
        ShortcutTarget::PluginAction { id } => {
            let id = builder.create_string(id);
            let target = fb::ShortcutPluginActionTarget::create(
                builder,
                &fb::ShortcutPluginActionTargetArgs { id: Some(id) },
            );
            (
                fb::ShortcutTarget::ShortcutPluginActionTarget,
                target.as_union_value(),
            )
        }
        ShortcutTarget::DenialAction { action } => {
            let target = fb::ShortcutDenialActionTarget::create(
                builder,
                &fb::ShortcutDenialActionTargetArgs {
                    action: shortcut_action_to_wire(*action),
                },
            );
            (
                fb::ShortcutTarget::ShortcutDenialActionTarget,
                target.as_union_value(),
            )
        }
        ShortcutTarget::Spawn {
            command,
            desktop_file_id,
        } => {
            let command = command
                .iter()
                .map(|argument| builder.create_string(argument))
                .collect::<Vec<_>>();
            let command = builder.create_vector(&command);
            let desktop_file_id = desktop_file_id
                .as_deref()
                .map(|desktop_file_id| builder.create_string(desktop_file_id));
            let target = fb::ShortcutSpawnTarget::create(
                builder,
                &fb::ShortcutSpawnTargetArgs {
                    command: Some(command),
                    desktop_file_id,
                },
            );
            (
                fb::ShortcutTarget::ShortcutSpawnTarget,
                target.as_union_value(),
            )
        }
        ShortcutTarget::SpawnSh { command } => {
            let command = builder.create_string(command);
            let target = fb::ShortcutSpawnShTarget::create(
                builder,
                &fb::ShortcutSpawnShTargetArgs {
                    command: Some(command),
                },
            );
            (
                fb::ShortcutTarget::ShortcutSpawnShTarget,
                target.as_union_value(),
            )
        }
    };
    fb::ShortcutBinding::create(
        builder,
        &fb::ShortcutBindingArgs {
            shortcut: Some(shortcut),
            target_type,
            target: Some(target),
        },
    )
}

fn shortcut_action_to_wire(action: ShortcutAction) -> fb::ShortcutActionKind {
    match action {
        ShortcutAction::Shutdown => fb::ShortcutActionKind::Shutdown,
        ShortcutAction::OpenApplications => fb::ShortcutActionKind::OpenApplications,
        ShortcutAction::OpenDashboard => fb::ShortcutActionKind::OpenDashboard,
        ShortcutAction::ToggleOverview => fb::ShortcutActionKind::ToggleOverview,
        ShortcutAction::OpenOverview => fb::ShortcutActionKind::OpenOverview,
        ShortcutAction::CloseOverview => fb::ShortcutActionKind::CloseOverview,
        ShortcutAction::ToggleVerticalMaximize => fb::ShortcutActionKind::ToggleVerticalMaximize,
        ShortcutAction::ResizeGrowWidth => fb::ShortcutActionKind::ResizeGrowWidth,
        ShortcutAction::ResizeShrinkWidth => fb::ShortcutActionKind::ResizeShrinkWidth,
        ShortcutAction::ResizeGrowHeight => fb::ShortcutActionKind::ResizeGrowHeight,
        ShortcutAction::ResizeShrinkHeight => fb::ShortcutActionKind::ResizeShrinkHeight,
        ShortcutAction::ResetWindowHeight => fb::ShortcutActionKind::ResetWindowHeight,
        ShortcutAction::ResetWindowWidth => fb::ShortcutActionKind::ResetWindowWidth,
        ShortcutAction::CyclePresetWindowWidth => fb::ShortcutActionKind::CyclePresetWindowWidth,
        ShortcutAction::WindowSwitcher => fb::ShortcutActionKind::WindowSwitcher,
        ShortcutAction::OpenClipboard => fb::ShortcutActionKind::OpenClipboard,
        ShortcutAction::CaptureRegion => fb::ShortcutActionKind::CaptureRegion,
        ShortcutAction::CloseWindow => fb::ShortcutActionKind::CloseWindow,
        ShortcutAction::MinimizeWindow => fb::ShortcutActionKind::MinimizeWindow,
        ShortcutAction::MinimizeAllWindows => fb::ShortcutActionKind::MinimizeAllWindows,
        ShortcutAction::ToggleMaximize => fb::ShortcutActionKind::ToggleMaximize,
        ShortcutAction::ToggleFullscreen => fb::ShortcutActionKind::ToggleFullscreen,
        ShortcutAction::ToggleWindowAlwaysOnTop => fb::ShortcutActionKind::ToggleWindowAlwaysOnTop,
        ShortcutAction::ReleasePointer => fb::ShortcutActionKind::ReleasePointer,
        ShortcutAction::LockScreen => fb::ShortcutActionKind::LockScreen,
        ShortcutAction::VolumeUp => fb::ShortcutActionKind::VolumeUp,
        ShortcutAction::VolumeDown => fb::ShortcutActionKind::VolumeDown,
        ShortcutAction::VolumeMute => fb::ShortcutActionKind::VolumeMute,
        ShortcutAction::BrightnessUp => fb::ShortcutActionKind::BrightnessUp,
        ShortcutAction::BrightnessDown => fb::ShortcutActionKind::BrightnessDown,
        ShortcutAction::NextKeyboardLayout => fb::ShortcutActionKind::NextKeyboardLayout,
        ShortcutAction::PreviousKeyboardLayout => fb::ShortcutActionKind::PreviousKeyboardLayout,
        ShortcutAction::OpenSettings => fb::ShortcutActionKind::OpenSettings,
        ShortcutAction::FocusLeft => fb::ShortcutActionKind::FocusLeft,
        ShortcutAction::FocusRight => fb::ShortcutActionKind::FocusRight,
        ShortcutAction::FocusUp => fb::ShortcutActionKind::FocusUp,
        ShortcutAction::FocusDown => fb::ShortcutActionKind::FocusDown,
        ShortcutAction::FocusNextMonitor => fb::ShortcutActionKind::FocusNextMonitor,
        ShortcutAction::FocusPreviousMonitor => fb::ShortcutActionKind::FocusPreviousMonitor,
        ShortcutAction::SwapLeft => fb::ShortcutActionKind::SwapLeft,
        ShortcutAction::SwapRight => fb::ShortcutActionKind::SwapRight,
        ShortcutAction::SwapUp => fb::ShortcutActionKind::SwapUp,
        ShortcutAction::SwapDown => fb::ShortcutActionKind::SwapDown,
        ShortcutAction::PreviousWorkspace => fb::ShortcutActionKind::PreviousWorkspace,
        ShortcutAction::NextWorkspace => fb::ShortcutActionKind::NextWorkspace,
        ShortcutAction::MoveToPreviousWorkspace => fb::ShortcutActionKind::MoveToPreviousWorkspace,
        ShortcutAction::MoveToNextWorkspace => fb::ShortcutActionKind::MoveToNextWorkspace,
        ShortcutAction::SwitchWorkspace1 => fb::ShortcutActionKind::SwitchWorkspace1,
        ShortcutAction::SwitchWorkspace2 => fb::ShortcutActionKind::SwitchWorkspace2,
        ShortcutAction::SwitchWorkspace3 => fb::ShortcutActionKind::SwitchWorkspace3,
        ShortcutAction::SwitchWorkspace4 => fb::ShortcutActionKind::SwitchWorkspace4,
        ShortcutAction::SwitchWorkspace5 => fb::ShortcutActionKind::SwitchWorkspace5,
        ShortcutAction::SwitchWorkspace6 => fb::ShortcutActionKind::SwitchWorkspace6,
        ShortcutAction::SwitchWorkspace7 => fb::ShortcutActionKind::SwitchWorkspace7,
        ShortcutAction::SwitchWorkspace8 => fb::ShortcutActionKind::SwitchWorkspace8,
        ShortcutAction::SwitchWorkspace9 => fb::ShortcutActionKind::SwitchWorkspace9,
        ShortcutAction::MoveToWorkspace1 => fb::ShortcutActionKind::MoveToWorkspace1,
        ShortcutAction::MoveToWorkspace2 => fb::ShortcutActionKind::MoveToWorkspace2,
        ShortcutAction::MoveToWorkspace3 => fb::ShortcutActionKind::MoveToWorkspace3,
        ShortcutAction::MoveToWorkspace4 => fb::ShortcutActionKind::MoveToWorkspace4,
        ShortcutAction::MoveToWorkspace5 => fb::ShortcutActionKind::MoveToWorkspace5,
        ShortcutAction::MoveToWorkspace6 => fb::ShortcutActionKind::MoveToWorkspace6,
        ShortcutAction::MoveToWorkspace7 => fb::ShortcutActionKind::MoveToWorkspace7,
        ShortcutAction::MoveToWorkspace8 => fb::ShortcutActionKind::MoveToWorkspace8,
        ShortcutAction::MoveToWorkspace9 => fb::ShortcutActionKind::MoveToWorkspace9,
        ShortcutAction::ScrollLayoutUp => fb::ShortcutActionKind::ScrollLayoutUp,
        ShortcutAction::ScrollLayoutDown => fb::ShortcutActionKind::ScrollLayoutDown,
    }
}

fn shortcut_input_kind_to_wire(kind: ShortcutInputKind) -> fb::ShortcutInputKind {
    match kind {
        ShortcutInputKind::Key => fb::ShortcutInputKind::Key,
        ShortcutInputKind::Gesture => fb::ShortcutInputKind::Gesture,
        ShortcutInputKind::Pointer => fb::ShortcutInputKind::Pointer,
    }
}

fn shortcut_input_category_to_wire(category: ShortcutInputCategory) -> fb::ShortcutInputCategory {
    match category {
        ShortcutInputCategory::Modifier => fb::ShortcutInputCategory::Modifier,
        ShortcutInputCategory::Navigation => fb::ShortcutInputCategory::Navigation,
        ShortcutInputCategory::Editing => fb::ShortcutInputCategory::Editing,
        ShortcutInputCategory::Punctuation => fb::ShortcutInputCategory::Punctuation,
        ShortcutInputCategory::Function => fb::ShortcutInputCategory::Function,
        ShortcutInputCategory::Media => fb::ShortcutInputCategory::Media,
        ShortcutInputCategory::Hardware => fb::ShortcutInputCategory::Hardware,
        ShortcutInputCategory::Special => fb::ShortcutInputCategory::Special,
        ShortcutInputCategory::Gesture => fb::ShortcutInputCategory::Gesture,
        ShortcutInputCategory::Pointer => fb::ShortcutInputCategory::Pointer,
    }
}

use super::*;

pub(super) fn handle_connection(
    mut stream: UnixStream,
    publisher: &OutputControlPublisher,
    events: &SyncSender<ControlEvent>,
    stopping: &AtomicBool,
) -> io::Result<()> {
    stream.set_nonblocking(false)?;
    stream.set_read_timeout(Some(CLIENT_IO_TIMEOUT))?;
    stream.set_write_timeout(Some(CLIENT_IO_TIMEOUT))?;

    let request = match read_request(&stream) {
        Ok(request) => request,
        Err(error) => {
            return write_response(
                &mut stream,
                &error_response(None, "invalid_request", error.to_string()),
            );
        }
    };
    if request.version != PROTOCOL_VERSION {
        return write_response(
            &mut stream,
            &error_response(
                Some(request.id),
                "unsupported_version",
                format!(
                    "protocol version {} is unsupported; Denial provides version {}",
                    request.version, PROTOCOL_VERSION
                ),
            ),
        );
    }

    if request.method == "settings.document.subscribe" {
        return stream_settings_documents(&mut stream, request.id, publisher, stopping);
    }

    let response = match request.method.as_str() {
        "windows.get" => windows::response(request, events),
        "outputs.get" => success_response(request.id, publisher.snapshot()),
        "wallpaper.status" => success_response(request.id, publisher.wallpaper_status()),
        method if method.starts_with("color.") => color::response(request, events),
        method
            if method.starts_with("refresh.")
                || method.starts_with("denial.")
                || method.starts_with("outputs.")
                || method.starts_with("shell.") =>
        {
            return display(stream, request, events);
        }
        method
            if method.starts_with("settings.document.")
                || method.starts_with("settings.keyboard.")
                || method.starts_with("settings.input.")
                || method.starts_with("settings.touchpad.")
                || method.starts_with("settings.mouse.")
                || method.starts_with("settings.plugins.") =>
        {
            return settings(stream, request, events);
        }
        method if method.starts_with("settings.shortcuts.") => {
            return shortcuts(stream, request, events);
        }
        method if method.starts_with("audio.") => return audio(stream, request, events),
        method if method.starts_with("brightness.") => return brightness(stream, request, events),
        method if method.starts_with("flashlight.") || method.starts_with("software_dimming.") => {
            return lighting(stream, request, events);
        }
        method if method.starts_with("ui.") => return ui(stream, request, events),
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn display(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "refresh.hold" | "refresh.release" => {
            let hold = request.method == "refresh.hold";
            let parameters = match parse_settings_params::<RefreshHoldParams>(
                request.id,
                request.params,
            ) {
                Ok(parameters)
                    if !parameters.holder.is_empty()
                        && parameters.holder.len() <= 64
                        && (!hold || parameters.millihertz.is_some_and(|rate| rate > 0)) =>
                {
                    parameters
                }
                Ok(_) => {
                    return write_response(
                        &mut stream,
                        &error_response(
                            Some(request.id),
                            "invalid_params",
                            "a refresh hold names its holder (1-64 bytes) and, to hold, a positive rate in millihertz",
                        ),
                    );
                }
                Err(response) => return write_response(&mut stream, &response),
            };
            let millihertz = parameters.millihertz.filter(|_| hold);
            let event = ControlEvent::RefreshHold {
                holder: parameters.holder.clone(),
                millihertz,
                owner: millihertz.and_then(|_| peer_pidfd(&stream)),
            };
            match events.try_send(event) {
                Ok(()) => success_response(
                    request.id,
                    json!({ "holder": parameters.holder, "millihertz": millihertz }),
                ),
                Err(mpsc::TrySendError::Full(_)) => error_response(
                    Some(request.id),
                    "busy",
                    "the compositor control queue is full",
                ),
                Err(mpsc::TrySendError::Disconnected(_)) => error_response(
                    Some(request.id),
                    "unavailable",
                    "the compositor control queue is unavailable",
                ),
            }
        }
        "denial.version" => success_response(
            request.id,
            json!({
                "version": denial_core::version(),
                "build": denial_core::BUILD_IDENTITY,
            }),
        ),
        "outputs.apply" => {
            let configuration =
                match serde_json::from_value::<ApplyOutputConfiguration>(request.params) {
                    Ok(configuration) => configuration,
                    Err(error) => {
                        return write_response(
                            &mut stream,
                            &error_response(Some(request.id), "invalid_params", error.to_string()),
                        );
                    }
                };
            let (reply, result) = mpsc::sync_channel(1);
            let pending = PendingOutputApply {
                configuration,
                reply,
            };
            match events.try_send(ControlEvent::OutputApply(pending)) {
                Err(mpsc::TrySendError::Full(_)) => error_response(
                    Some(request.id),
                    "busy",
                    "the compositor output transaction queue is full",
                ),
                Err(mpsc::TrySendError::Disconnected(_)) => error_response(
                    Some(request.id),
                    "unavailable",
                    "the compositor output transaction queue is unavailable",
                ),
                Ok(()) => match result.recv_timeout(APPLY_TIMEOUT) {
                    Ok(Ok(snapshot)) => success_response(request.id, snapshot),
                    Ok(Err(error)) => error_response(Some(request.id), &error.code, error.message),
                    Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                        Some(request.id),
                        "timeout",
                        "the compositor did not finish the output transaction in time",
                    ),
                    Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                        Some(request.id),
                        "unavailable",
                        "the compositor stopped before finishing the output transaction",
                    ),
                },
            }
        }
        "outputs.confirm" | "outputs.rollback" => {
            let parameters =
                match serde_json::from_value::<OutputConfirmationParams>(request.params) {
                    Ok(parameters) if parameters.token != 0 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "output confirmation token must be nonzero",
                            ),
                        );
                    }
                    Err(error) => {
                        return write_response(
                            &mut stream,
                            &error_response(Some(request.id), "invalid_params", error.to_string()),
                        );
                    }
                };
            let action = if request.method == "outputs.confirm" {
                OutputConfirmationAction::Keep
            } else {
                OutputConfirmationAction::Rollback
            };
            queue_output_confirmation(request.id, parameters.token, action, events)
        }
        "shell.wallpaper.open" => {
            queue_shell_control(request.id, ShellControlCommand::OpenWallpaper, events)
        }
        "shell.lockScreen.edit" => {
            queue_shell_control(request.id, ShellControlCommand::EditLockScreen, events)
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn settings(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "settings.document.get" => {
            queue_settings(request.id, SettingsControlCommand::ReadDocument, events)
        }
        "settings.document.apply" => {
            let parameters = match serde_json::from_value::<SettingsDocumentWriteParams>(
                request.params,
            ) {
                Ok(parameters)
                    if parameters.expected_revision != 0
                        && !parameters.document.is_empty()
                        && parameters.document.len() <= MAX_REQUEST_BYTES =>
                {
                    parameters
                }
                Ok(_) => {
                    return write_response(
                        &mut stream,
                        &error_response(
                            Some(request.id),
                            "invalid_params",
                            "settings revision must be nonzero and the document must be nonempty",
                        ),
                    );
                }
                Err(error) => {
                    return write_response(
                        &mut stream,
                        &error_response(Some(request.id), "invalid_params", error.to_string()),
                    );
                }
            };
            queue_settings(
                request.id,
                SettingsControlCommand::WriteDocument {
                    expected_revision: parameters.expected_revision,
                    document: parameters.document,
                },
                events,
            )
        }
        "settings.keyboard.get" => {
            queue_settings(request.id, SettingsControlCommand::ReadKeyboard, events)
        }
        "settings.keyboard.apply" => {
            let parameters =
                match parse_settings_params::<KeyboardWriteParams>(request.id, request.params) {
                    Ok(parameters) if parameters.expected_revision != 0 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "settings revision must be nonzero",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::WriteKeyboard {
                    expected_revision: parameters.expected_revision,
                    keyboard: parameters.keyboard,
                },
                events,
            )
        }
        "settings.input.get" => {
            queue_settings(request.id, SettingsControlCommand::ReadInputDevices, events)
        }
        "settings.touchpad.apply" => {
            let parameters =
                match parse_settings_params::<TouchpadWriteParams>(request.id, request.params) {
                    Ok(parameters) if parameters.expected_revision != 0 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "settings revision must be nonzero",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::WriteTouchpad {
                    expected_revision: parameters.expected_revision,
                    touchpad: parameters.touchpad,
                },
                events,
            )
        }
        "settings.mouse.apply" => {
            let parameters =
                match parse_settings_params::<MouseWriteParams>(request.id, request.params) {
                    Ok(parameters) if parameters.expected_revision != 0 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "settings revision must be nonzero",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::WriteMouse {
                    expected_revision: parameters.expected_revision,
                    mouse: parameters.mouse,
                },
                events,
            )
        }
        "settings.plugins.get" => {
            queue_settings(request.id, SettingsControlCommand::ReadPluginPages, events)
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn shortcuts(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "settings.shortcuts.get" => {
            queue_settings(request.id, SettingsControlCommand::ReadShortcuts, events)
        }
        "settings.shortcuts.validate" => {
            let parameters =
                match parse_settings_params::<ShortcutValidationParams>(request.id, request.params)
                {
                    Ok(parameters) => parameters,
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::ValidateShortcut {
                    shortcut: parameters.shortcut,
                    existing_shortcut: parameters.existing_shortcut,
                },
                events,
            )
        }
        "settings.shortcuts.add" => {
            let parameters =
                match parse_settings_params::<ShortcutWriteParams>(request.id, request.params) {
                    Ok(parameters) if parameters.expected_revision != 0 => parameters,
                    Ok(_) => return write_response(&mut stream, &invalid_revision(request.id)),
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::AddShortcut {
                    expected_revision: parameters.expected_revision,
                    shortcut: parameters.shortcut,
                },
                events,
            )
        }
        "settings.shortcuts.update" => {
            let parameters =
                match parse_settings_params::<ShortcutUpdateParams>(request.id, request.params) {
                    Ok(parameters)
                        if parameters.expected_revision != 0
                            && !parameters.existing_shortcut.is_empty() =>
                    {
                        parameters
                    }
                    Ok(_) => return write_response(&mut stream, &invalid_revision(request.id)),
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::UpdateShortcut {
                    expected_revision: parameters.expected_revision,
                    existing_shortcut: parameters.existing_shortcut,
                    shortcut: parameters.shortcut,
                },
                events,
            )
        }
        "settings.shortcuts.remove" => {
            let parameters =
                match parse_settings_params::<ShortcutRemoveParams>(request.id, request.params) {
                    Ok(parameters)
                        if parameters.expected_revision != 0 && !parameters.shortcut.is_empty() =>
                    {
                        parameters
                    }
                    Ok(_) => return write_response(&mut stream, &invalid_revision(request.id)),
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::RemoveShortcut {
                    expected_revision: parameters.expected_revision,
                    shortcut: parameters.shortcut,
                },
                events,
            )
        }
        "settings.shortcuts.restore" => {
            let parameters =
                match parse_settings_params::<RevisionParams>(request.id, request.params) {
                    Ok(parameters) if parameters.expected_revision != 0 => parameters,
                    Ok(_) => return write_response(&mut stream, &invalid_revision(request.id)),
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_settings(
                request.id,
                SettingsControlCommand::RestoreShortcuts {
                    expected_revision: parameters.expected_revision,
                },
                events,
            )
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn audio(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "audio.get" => queue_system_control(
            request.id,
            SystemControlCommand::Audio(AudioRequest::ReadLevel),
            events,
        ),
        "audio.set" => {
            let parameters =
                match parse_settings_params::<AudioLevelParams>(request.id, request.params) {
                    Ok(parameters) if parameters.percent <= 100 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "audio percent must be between 0 and 100",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_system_control(
                request.id,
                SystemControlCommand::Audio(AudioRequest::SetLevel {
                    level: f64::from(parameters.percent) / 100.0,
                    request_serial: parameters.request_serial,
                }),
                events,
            )
        }
        "audio.streams.get" => queue_system_control(
            request.id,
            SystemControlCommand::Audio(AudioRequest::RequestStreams),
            events,
        ),
        "audio.stream.set" => {
            let parameters =
                match parse_settings_params::<AudioStreamLevelParams>(request.id, request.params) {
                    Ok(parameters) if parameters.percent <= 100 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "audio percent must be between 0 and 100",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_system_control(
                request.id,
                SystemControlCommand::Audio(AudioRequest::SetStreamLevel {
                    stream_id: parameters.stream_id,
                    level: f64::from(parameters.percent) / 100.0,
                }),
                events,
            )
        }
        "audio.devices.get" => queue_system_control(
            request.id,
            SystemControlCommand::Audio(AudioRequest::RequestDevices),
            events,
        ),
        "audio.device.set" => {
            let parameters =
                match parse_settings_params::<AudioDeviceParams>(request.id, request.params) {
                    Ok(parameters)
                        if !parameters.name.is_empty()
                            && parameters.name.len() <= 1024
                            && !parameters.name.contains('\0') =>
                    {
                        parameters
                    }
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "audio device name must be between 1 and 1024 bytes",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_system_control(
                request.id,
                SystemControlCommand::Audio(AudioRequest::SetDevice {
                    name: parameters.name,
                }),
                events,
            )
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn brightness(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "brightness.get" => {
            let parameters =
                match parse_settings_params::<BrightnessParams>(request.id, request.params) {
                    Ok(parameters) if valid_brightness_target(&parameters) => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "brightness requires a valid monitor ID and connector",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_system_control(
                request.id,
                SystemControlCommand::Brightness(BrightnessRequest::Read {
                    connector: parameters.connector,
                    monitor_id: parameters.monitor_id,
                }),
                events,
            )
        }
        "brightness.set" => {
            let parameters =
                match parse_settings_params::<BrightnessLevelParams>(request.id, request.params) {
                    Ok(parameters)
                        if parameters.percent <= 100
                            && valid_brightness_values(
                                parameters.monitor_id,
                                &parameters.connector,
                            ) =>
                    {
                        parameters
                    }
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "brightness requires percent 0-100 and a valid output",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_system_control(
                request.id,
                SystemControlCommand::Brightness(BrightnessRequest::Set {
                    connector: parameters.connector,
                    monitor_id: parameters.monitor_id,
                    level: f64::from(parameters.percent) / 100.0,
                }),
                events,
            )
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn lighting(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "flashlight.get" => queue_system_control(
            request.id,
            SystemControlCommand::Flashlight(FlashlightRequest::Read),
            events,
        ),
        "flashlight.set" => {
            let parameters =
                match parse_settings_params::<FlashlightSetParams>(request.id, request.params) {
                    Ok(parameters) if parameters.percent.is_none_or(|value| value <= 100) => {
                        parameters
                    }
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "flashlight percent must be between 0 and 100",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_system_control(
                request.id,
                SystemControlCommand::Flashlight(FlashlightRequest::Set {
                    on: parameters.on,
                    level: parameters
                        .percent
                        .filter(|value| *value > 0)
                        .map(|value| f64::from(value) / 100.0),
                }),
                events,
            )
        }
        "flashlight.toggle" => queue_system_control(
            request.id,
            SystemControlCommand::Flashlight(FlashlightRequest::Toggle),
            events,
        ),
        "software_dimming.get" => {
            let parameters =
                match parse_settings_params::<SoftwareDimmingParams>(request.id, request.params) {
                    Ok(parameters) if parameters.monitor_id > 0 => parameters,
                    Ok(_) => {
                        return write_response(
                            &mut stream,
                            &error_response(
                                Some(request.id),
                                "invalid_params",
                                "software dimming requires a positive monitor ID",
                            ),
                        );
                    }
                    Err(response) => return write_response(&mut stream, &response),
                };
            queue_software_dimming(
                request.id,
                SoftwareDimmingRequest::Read {
                    output: denial_core::topology::OutputId(parameters.monitor_id as u64),
                },
                events,
            )
        }
        "software_dimming.set" => {
            let parameters = match parse_settings_params::<SoftwareDimmingLevelParams>(
                request.id,
                request.params,
            ) {
                Ok(parameters) if parameters.monitor_id > 0 && parameters.percent <= 100 => {
                    parameters
                }
                Ok(_) => {
                    return write_response(
                        &mut stream,
                        &error_response(
                            Some(request.id),
                            "invalid_params",
                            "software dimming requires percent 0-100 and a positive monitor ID",
                        ),
                    );
                }
                Err(response) => return write_response(&mut stream, &response),
            };
            queue_software_dimming(
                request.id,
                SoftwareDimmingRequest::Set {
                    output: denial_core::topology::OutputId(parameters.monitor_id as u64),
                    level: f64::from(parameters.percent) / 100.0,
                },
                events,
            )
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn ui(
    mut stream: UnixStream,
    request: RequestEnvelope,
    events: &SyncSender<ControlEvent>,
) -> io::Result<()> {
    let response = match request.method.as_str() {
        "ui.get" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::Query,
            None,
            false,
            events,
        ),
        "ui.live.enable" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::EnableLiveDevelopment,
            None,
            false,
            events,
        ),
        "ui.live.disable" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::DisableLiveDevelopment,
            None,
            false,
            events,
        ),
        "ui.activate" => {
            let parameters = match serde_json::from_value::<UiWorkspaceParams>(request.params) {
                Ok(parameters) => parameters,
                Err(error) => {
                    return write_response(
                        &mut stream,
                        &error_response(Some(request.id), "invalid_params", error.to_string()),
                    );
                }
            };
            queue_ui_development(
                request.id,
                UiDevelopmentCommandKind::ActivatePluginBundle,
                Some(parameters.path),
                false,
                events,
            )
        }
        "ui.workspace.set" => {
            let parameters = match serde_json::from_value::<UiWorkspaceParams>(request.params) {
                Ok(parameters) => parameters,
                Err(error) => {
                    return write_response(
                        &mut stream,
                        &error_response(Some(request.id), "invalid_params", error.to_string()),
                    );
                }
            };
            queue_ui_development(
                request.id,
                UiDevelopmentCommandKind::SetWorkspace,
                Some(parameters.path),
                false,
                events,
            )
        }
        "ui.reload" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::HotReload,
            None,
            false,
            events,
        ),
        "ui.restart" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::HotRestart,
            None,
            false,
            events,
        ),
        "ui.build" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::BuildAndActivateOptimized,
            None,
            false,
            events,
        ),
        "ui.restore" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::RestoreOfficial,
            None,
            false,
            events,
        ),
        "ui.revert" => queue_ui_development(
            request.id,
            UiDevelopmentCommandKind::RevertLastWorking,
            None,
            false,
            events,
        ),
        "ui.auto_reload.set" => {
            let parameters = match serde_json::from_value::<UiAutoReloadParams>(request.params) {
                Ok(parameters) => parameters,
                Err(error) => {
                    return write_response(
                        &mut stream,
                        &error_response(Some(request.id), "invalid_params", error.to_string()),
                    );
                }
            };
            queue_ui_development(
                request.id,
                UiDevelopmentCommandKind::SetAutoReload,
                None,
                parameters.enabled,
                events,
            )
        }
        _ => unknown_method(request),
    };
    write_response(&mut stream, &response)
}

fn parse_settings_params<T: for<'de> Deserialize<'de>>(id: u64, params: Value) -> Result<T, Value> {
    serde_json::from_value(params)
        .map_err(|error| error_response(Some(id), "invalid_params", error.to_string()))
}

fn invalid_revision(id: u64) -> Value {
    error_response(
        Some(id),
        "invalid_params",
        "settings revision and shortcut identity must be nonempty",
    )
}

fn valid_brightness_target(parameters: &BrightnessParams) -> bool {
    valid_brightness_values(parameters.monitor_id, &parameters.connector)
}

fn valid_brightness_values(monitor_id: i64, connector: &str) -> bool {
    monitor_id >= 0 && !connector.is_empty() && connector.len() <= 128 && !connector.contains('\0')
}

fn queue_settings(
    id: u64,
    command: SettingsControlCommand,
    events: &SyncSender<ControlEvent>,
) -> Value {
    let (reply, result) = mpsc::sync_channel(1);
    let pending = PendingSettingsControl { command, reply };
    match events.try_send(ControlEvent::Settings(pending)) {
        Err(mpsc::TrySendError::Full(_)) => {
            error_response(Some(id), "busy", "the compositor control queue is full")
        }
        Err(mpsc::TrySendError::Disconnected(_)) => error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        ),
        Ok(()) => match result.recv_timeout(SETTINGS_COMMAND_TIMEOUT) {
            Ok(Ok(document)) => success_response(id, document),
            Ok(Err(error)) => error_response(Some(id), &error.code, error.message),
            Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                Some(id),
                "timeout",
                "the compositor did not process the settings request in time",
            ),
            Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                Some(id),
                "unavailable",
                "the compositor stopped before processing the settings request",
            ),
        },
    }
}

fn queue_shell_control(
    id: u64,
    command: ShellControlCommand,
    events: &SyncSender<ControlEvent>,
) -> Value {
    let (reply, result) = mpsc::sync_channel(1);
    let pending = PendingShellControl { command, reply };
    match events.try_send(ControlEvent::Shell(pending)) {
        Err(mpsc::TrySendError::Full(_)) => {
            error_response(Some(id), "busy", "the compositor control queue is full")
        }
        Err(mpsc::TrySendError::Disconnected(_)) => error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        ),
        Ok(()) => match result.recv_timeout(SHELL_COMMAND_TIMEOUT) {
            Ok(Ok(())) => success_response(id, json!({})),
            Ok(Err(error)) => error_response(Some(id), &error.code, error.message),
            Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                Some(id),
                "timeout",
                "the compositor did not process the shell command in time",
            ),
            Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                Some(id),
                "unavailable",
                "the compositor stopped before processing the shell command",
            ),
        },
    }
}

fn queue_system_control(
    id: u64,
    command: SystemControlCommand,
    events: &SyncSender<ControlEvent>,
) -> Value {
    let (reply, result) = mpsc::sync_channel(1);
    let pending = PendingSystemControl { command, reply };
    match events.try_send(ControlEvent::SystemControl(pending)) {
        Err(mpsc::TrySendError::Full(_)) => {
            error_response(Some(id), "busy", "the compositor control queue is full")
        }
        Err(mpsc::TrySendError::Disconnected(_)) => error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        ),
        Ok(()) => match result.recv_timeout(SYSTEM_CONTROL_TIMEOUT) {
            Ok(Ok(state)) => success_response(id, state),
            Ok(Err(error)) => error_response(Some(id), &error.code, error.message),
            Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                Some(id),
                "timeout",
                "the compositor did not process the system-control request in time",
            ),
            Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                Some(id),
                "unavailable",
                "the compositor stopped before processing the system-control request",
            ),
        },
    }
}

fn queue_software_dimming(
    id: u64,
    command: SoftwareDimmingRequest,
    events: &SyncSender<ControlEvent>,
) -> Value {
    let (reply, result) = mpsc::sync_channel(1);
    let pending = PendingSoftwareDimming { command, reply };
    match events.try_send(ControlEvent::SoftwareDimming(pending)) {
        Err(mpsc::TrySendError::Full(_)) => {
            error_response(Some(id), "busy", "the compositor control queue is full")
        }
        Err(mpsc::TrySendError::Disconnected(_)) => error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        ),
        Ok(()) => match result.recv_timeout(SYSTEM_CONTROL_TIMEOUT) {
            Ok(Ok(state)) => success_response(id, state),
            Ok(Err(error)) => error_response(Some(id), &error.code, error.message),
            Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                Some(id),
                "timeout",
                "the compositor did not process the software-dimming request in time",
            ),
            Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                Some(id),
                "unavailable",
                "the compositor stopped before processing the software-dimming request",
            ),
        },
    }
}

fn queue_output_confirmation(
    id: u64,
    token: u64,
    action: OutputConfirmationAction,
    events: &SyncSender<ControlEvent>,
) -> Value {
    let (reply, result) = mpsc::sync_channel(1);
    let pending = PendingOutputConfirmation {
        token,
        action,
        reply,
    };
    match events.try_send(ControlEvent::OutputConfirmation(pending)) {
        Err(mpsc::TrySendError::Full(_)) => {
            error_response(Some(id), "busy", "the compositor control queue is full")
        }
        Err(mpsc::TrySendError::Disconnected(_)) => error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        ),
        Ok(()) => match result.recv_timeout(APPLY_TIMEOUT) {
            Ok(Ok(())) => success_response(id, json!({})),
            Ok(Err(error)) => error_response(Some(id), &error.code, error.message),
            Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                Some(id),
                "timeout",
                "the compositor did not process the output confirmation in time",
            ),
            Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                Some(id),
                "unavailable",
                "the compositor stopped before processing the output confirmation",
            ),
        },
    }
}

fn queue_ui_development(
    id: u64,
    kind: UiDevelopmentCommandKind,
    workspace: Option<PathBuf>,
    auto_reload: bool,
    events: &SyncSender<ControlEvent>,
) -> Value {
    let request_id = match u32::try_from(id).ok().filter(|id| *id != 0) {
        Some(request_id) => request_id,
        None => {
            return error_response(
                Some(id),
                "invalid_request",
                "UI-development request IDs must fit a nonzero uint32",
            );
        }
    };
    let command = match UiDevelopmentCommand::from_control(kind, request_id, workspace, auto_reload)
    {
        Ok(command) => command,
        Err(error) => {
            return error_response(Some(id), "invalid_params", error.to_string());
        }
    };
    let (reply, result) = mpsc::sync_channel(1);
    let pending = PendingUiDevelopment { command, reply };
    match events.try_send(ControlEvent::UiDevelopment(pending)) {
        Err(mpsc::TrySendError::Full(_)) => {
            error_response(Some(id), "busy", "the compositor control queue is full")
        }
        Err(mpsc::TrySendError::Disconnected(_)) => error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        ),
        Ok(()) => match result.recv_timeout(UI_COMMAND_TIMEOUT) {
            Ok(Ok(snapshot)) => success_response(id, snapshot),
            Ok(Err(error)) => error_response(Some(id), &error.code, error.message),
            Err(mpsc::RecvTimeoutError::Timeout) => error_response(
                Some(id),
                "timeout",
                "the compositor did not process the UI-development command in time",
            ),
            Err(mpsc::RecvTimeoutError::Disconnected) => error_response(
                Some(id),
                "unavailable",
                "the compositor stopped before processing the UI-development command",
            ),
        },
    }
}

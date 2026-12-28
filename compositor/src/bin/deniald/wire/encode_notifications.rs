//! Desktop notification and XEmbed tray events.

use super::*;

impl WireBridge {
    pub fn encode_notification_event(
        &mut self,
        event: &NotificationEvent,
    ) -> Result<&[u8], WireError> {
        validate_notification_event(event)?;
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        encode_notification_event(&mut self.outbound_builder, sequence, event)?;
        Ok(self.outbound_builder.finished_data())
    }

    pub fn encode_xembed_tray_event(
        &mut self,
        event: &XEmbedTrayEvent,
    ) -> Result<&[u8], WireError> {
        if event.window_id == 0
            || event.icon.as_ref().is_some_and(|icon| {
                icon.window_id != event.window_id
                    || icon.title.len() > MAX_STRING_BYTES
                    || icon.width == 0
                    || icon.height == 0
                    || icon.width > 512
                    || icon.height > 512
                    || icon.rgba.len()
                        != (icon.width as usize)
                            .saturating_mul(icon.height as usize)
                            .saturating_mul(4)
                    || icon.rgba.len() > 512 * 1024
            })
            || (event.kind == XEmbedTrayEventKind::Removed) != event.icon.is_none()
        {
            return Err(WireError::Payload);
        }
        let sequence = self.take_sequence();
        self.outbound_builder.reset();
        encode_xembed_tray_event(&mut self.outbound_builder, sequence, event)?;
        Ok(self.outbound_builder.finished_data())
    }
}

fn encode_notification_event(
    builder: &mut FlatBufferBuilder<'_>,
    sequence: u64,
    event: &NotificationEvent,
) -> Result<(), WireError> {
    let notification = event
        .notification
        .as_ref()
        .map(|notification| encode_notification(builder, notification));
    let kind = match event.kind {
        NotificationEventKind::Added => fb::DesktopNotificationEventKind::Added,
        NotificationEventKind::Replaced => fb::DesktopNotificationEventKind::Replaced,
        NotificationEventKind::Closed => fb::DesktopNotificationEventKind::Closed,
    };
    let event = fb::DesktopNotificationEvent::create(
        builder,
        &fb::DesktopNotificationEventArgs {
            kind,
            notification,
            notification_id: event.notification_id,
            close_reason: event.close_reason,
        },
    );
    let envelope = fb::Envelope::create(
        builder,
        &fb::EnvelopeArgs {
            protocol_version: PROTOCOL_VERSION,
            sequence,
            request_id: 0,
            payload_type: fb::Payload::DesktopNotificationEvent,
            payload: Some(event.as_union_value()),
        },
    );
    fb::finish_envelope_buffer(builder, envelope);
    validate_finished_message(builder)
}

fn encode_xembed_tray_event(
    builder: &mut FlatBufferBuilder<'_>,
    sequence: u64,
    event: &XEmbedTrayEvent,
) -> Result<(), WireError> {
    let icon = event.icon.as_ref().map(|source| {
        let title = builder.create_string(&source.title);
        let rgba = builder.create_vector(&source.rgba);
        fb::XEmbedTrayIcon::create(
            builder,
            &fb::XEmbedTrayIconArgs {
                window_id: source.window_id,
                title: Some(title),
                width: source.width,
                height: source.height,
                rgba: Some(rgba),
            },
        )
    });
    let kind = match event.kind {
        XEmbedTrayEventKind::Added => fb::XEmbedTrayEventKind::Added,
        XEmbedTrayEventKind::Updated => fb::XEmbedTrayEventKind::Updated,
        XEmbedTrayEventKind::Removed => fb::XEmbedTrayEventKind::Removed,
    };
    let event = fb::XEmbedTrayEvent::create(
        builder,
        &fb::XEmbedTrayEventArgs {
            kind,
            window_id: event.window_id,
            icon,
        },
    );
    let envelope = fb::Envelope::create(
        builder,
        &fb::EnvelopeArgs {
            protocol_version: PROTOCOL_VERSION,
            sequence,
            request_id: 0,
            payload_type: fb::Payload::XEmbedTrayEvent,
            payload: Some(event.as_union_value()),
        },
    );
    fb::finish_envelope_buffer(builder, envelope);
    validate_finished_message(builder)
}

fn encode_notification<'a>(
    builder: &mut FlatBufferBuilder<'a>,
    notification: &Notification,
) -> WIPOffset<fb::DesktopNotification<'a>> {
    let mut action_offsets = Vec::with_capacity(notification.actions.len());
    for action in &notification.actions {
        let key = builder.create_string(&action.key);
        let label = builder.create_string(&action.label);
        action_offsets.push(fb::DesktopNotificationAction::create(
            builder,
            &fb::DesktopNotificationActionArgs {
                key: Some(key),
                label: Some(label),
            },
        ));
    }
    let actions = builder.create_vector(&action_offsets);
    let image_data = notification.image_data.as_ref().map(|image| {
        let data = builder.create_vector(&image.data);
        fb::DesktopNotificationImageData::create(
            builder,
            &fb::DesktopNotificationImageDataArgs {
                width: image.width,
                height: image.height,
                row_stride: image.row_stride,
                has_alpha: image.has_alpha,
                bits_per_sample: image.bits_per_sample,
                channels: image.channels,
                data: Some(data),
            },
        )
    });
    let sender = builder.create_string(&notification.sender);
    let app_name = builder.create_string(&notification.app_name);
    let app_icon = builder.create_string(&notification.app_icon);
    let summary = builder.create_string(&notification.summary);
    let body = builder.create_string(&notification.body);
    let category = builder.create_string(&notification.category);
    let desktop_entry = builder.create_string(&notification.desktop_entry);
    let image_path = builder.create_string(&notification.image_path);
    let sound_name = builder.create_string(&notification.sound_name);
    let sound_file = builder.create_string(&notification.sound_file);
    let group_key = builder.create_string(&notification.group_key);
    let message_offsets = notification
        .messages
        .iter()
        .map(|message| {
            let sender = builder.create_string(&message.sender);
            let text = builder.create_string(&message.text);
            fb::DesktopNotificationMessage::create(
                builder,
                &fb::DesktopNotificationMessageArgs {
                    sender: Some(sender),
                    text: Some(text),
                },
            )
        })
        .collect::<Vec<_>>();
    let messages = builder.create_vector(&message_offsets);
    let urgency = match notification.urgency {
        NotificationUrgency::Low => fb::DesktopNotificationUrgency::Low,
        NotificationUrgency::Normal => fb::DesktopNotificationUrgency::Normal,
        NotificationUrgency::Critical => fb::DesktopNotificationUrgency::Critical,
    };
    fb::DesktopNotification::create(
        builder,
        &fb::DesktopNotificationArgs {
            id: notification.id,
            sender: Some(sender),
            app_name: Some(app_name),
            app_icon: Some(app_icon),
            summary: Some(summary),
            body: Some(body),
            actions: Some(actions),
            urgency,
            category: Some(category),
            desktop_entry: Some(desktop_entry),
            image_path: Some(image_path),
            image_data,
            resident: notification.resident,
            transient: notification.transient,
            suppress_sound: notification.suppress_sound,
            action_icons: notification.action_icons,
            sound_name: Some(sound_name),
            sound_file: Some(sound_file),
            x: notification.x,
            y: notification.y,
            has_position: notification.has_position,
            progress: notification.progress,
            has_progress: notification.has_progress,
            expire_timeout_ms: notification.expire_timeout_ms,
            alert: notification.alert,
            group_key: Some(group_key),
            group_summary: notification.group_summary,
            time_ms: notification.time_ms,
            messages: Some(messages),
            clearable: notification.clearable,
            answered: notification.answered,
        },
    )
}

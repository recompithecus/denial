//! What the shell hears about a screenshot besides the region selection:
//! that one waits for it (ScreenshotPending) and where one was saved
//! (ScreenshotSaved), for the post-capture preview card.

use super::*;

/// A screenshot written to disk, as ScreenshotSaved reports it.
#[derive(Clone, Debug, PartialEq)]
pub struct SavedScreenshot {
    pub path: String,
    /// What it shows, in scene logical pixels: x, y, width, height.
    pub rect: (f64, f64, f64, f64),
    /// Image pixels per logical pixel.
    pub scale: f64,
    pub pixel_width: u32,
    pub pixel_height: u32,
    /// The clipboard history item that holds the image, if one does.
    pub clipboard_item_id: Option<u64>,
    /// The selection's output for a region; none for the whole screen.
    pub monitor_id: Option<i64>,
    pub region: bool,
}

impl SavedScreenshot {
    fn validate(&self) -> Result<(), WireError> {
        let (x, y, width, height) = self.rect;
        if self.path.is_empty() || self.path.len() > MAX_STRING_BYTES || !self.path.starts_with('/')
        {
            return Err(WireError::String);
        }
        if ![x, y, width, height, self.scale]
            .iter()
            .all(|value| value.is_finite())
            || width <= 0.0
            || height <= 0.0
            || self.scale <= 0.0
            || self.pixel_width == 0
            || self.pixel_height == 0
        {
            return Err(WireError::Geometry);
        }
        if self.monitor_id.is_some_and(|monitor_id| monitor_id < 0)
            || self.clipboard_item_id == Some(0)
        {
            return Err(WireError::Identity);
        }
        Ok(())
    }
}

impl WireBridge {
    /// Asks the shell to clear what must stay out of screenshot
    /// `request_id`; it answers with the ScreenshotPrepared system command.
    pub fn encode_screenshot_pending(&mut self, request_id: u64) -> Result<&[u8], WireError> {
        if request_id == 0 {
            return Err(WireError::RequestId);
        }
        let sequence = self.take_sequence();
        let builder = &mut self.outbound_builder;
        builder.reset();
        let action = fb::ShellAction::create(
            builder,
            &fb::ShellActionArgs {
                action: fb::ShellActionKind::ScreenshotPending,
                monitor_id: -1,
                ..Default::default()
            },
        );
        finish_shell_action(builder, sequence, request_id, action)
    }

    pub fn encode_screenshot_saved(&mut self, saved: &SavedScreenshot) -> Result<&[u8], WireError> {
        saved.validate()?;
        let sequence = self.take_sequence();
        let builder = &mut self.outbound_builder;
        builder.reset();
        let path = builder.create_string(&saved.path);
        let (x, y, width, height) = saved.rect;
        let rect = fb::WireRect::new(x, y, width, height);
        let screenshot = fb::SavedScreenshot::create(
            builder,
            &fb::SavedScreenshotArgs {
                path: Some(path),
                rect: Some(&rect),
                scale: saved.scale,
                pixel_width: saved.pixel_width,
                pixel_height: saved.pixel_height,
                clipboard_item_id: saved.clipboard_item_id.unwrap_or(0),
                region: saved.region,
            },
        );
        let action = fb::ShellAction::create(
            builder,
            &fb::ShellActionArgs {
                action: fb::ShellActionKind::ScreenshotSaved,
                monitor_id: saved.monitor_id.unwrap_or(-1),
                has_monitor_id: saved.monitor_id.is_some(),
                screenshot: Some(screenshot),
                ..Default::default()
            },
        );
        finish_shell_action(builder, sequence, 0, action)
    }
}

fn finish_shell_action<'a>(
    builder: &'a mut FlatBufferBuilder<'static>,
    sequence: u64,
    request_id: u64,
    action: WIPOffset<fb::ShellAction<'static>>,
) -> Result<&'a [u8], WireError> {
    let envelope = fb::Envelope::create(
        builder,
        &fb::EnvelopeArgs {
            protocol_version: PROTOCOL_VERSION,
            sequence,
            request_id,
            payload_type: fb::Payload::ShellAction,
            payload: Some(action.as_union_value()),
        },
    );
    fb::finish_envelope_buffer(builder, envelope);
    validate_finished_message(builder)?;
    Ok(builder.finished_data())
}

#[cfg(test)]
#[path = "screenshot_notices_tests.rs"]
mod tests;

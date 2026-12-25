//! What Settings asks of a plugin's page, and the plugin's answer.

use super::*;
use crate::plugin_pages::{
    MAX_MESSAGE_BYTES as MAX_ANSWER_BYTES, PluginPageAnswer, PluginPageOutcome, PluginPagePress,
};

const MAX_PENDING_ANSWERS: usize = 32;

impl WireBridge {
    /// Settings reads the plugins' pages.
    pub fn encode_plugin_pages_read(&mut self) -> Result<&[u8], WireError> {
        self.encode_plugin_page_request(0, None)
    }

    /// The user pressed a button on a plugin's page; the shell answers under
    /// `request_id`.
    pub fn encode_plugin_page_press(
        &mut self,
        request_id: u64,
        press: &PluginPagePress,
    ) -> Result<&[u8], WireError> {
        if request_id == 0 {
            return Err(WireError::RequestId);
        }
        self.encode_plugin_page_request(request_id, Some(press))
    }

    fn encode_plugin_page_request(
        &mut self,
        request_id: u64,
        press: Option<&PluginPagePress>,
    ) -> Result<&[u8], WireError> {
        let sequence = self.take_sequence();
        let builder = &mut self.outbound_builder;
        builder.reset();
        let args = match press {
            None => fb::PluginPageRequestArgs::default(),
            Some(press) => fb::PluginPageRequestArgs {
                kind: fb::PluginPageRequestKind::Act,
                page: Some(builder.create_string(&press.page)),
                row: Some(builder.create_string(&press.row)),
                action: Some(builder.create_string(&press.action)),
                press_id: Some(builder.create_string(&press.request_id)),
            },
        };
        let request = fb::PluginPageRequest::create(builder, &args);
        let envelope = fb::Envelope::create(
            builder,
            &fb::EnvelopeArgs {
                protocol_version: PROTOCOL_VERSION,
                sequence,
                request_id,
                payload_type: fb::Payload::PluginPageRequest,
                payload: Some(request.as_union_value()),
            },
        );
        fb::finish_envelope_buffer(builder, envelope);
        Ok(builder.finished_data())
    }

    pub(super) fn receive_plugin_page_answer(
        &mut self,
        envelope: &fb::Envelope<'_>,
    ) -> Result<Option<&[u8]>, WireError> {
        if envelope.request_id() == 0 {
            return Err(WireError::RequestId);
        }
        if self.pending_plugin_page_answers.len() >= MAX_PENDING_ANSWERS {
            return Err(WireError::Count);
        }
        let response = envelope
            .payload_as_plugin_page_response()
            .ok_or(WireError::Payload)?;
        let message = response.message().unwrap_or_default();
        if message.len() > MAX_ANSWER_BYTES {
            return Err(WireError::String);
        }
        self.pending_plugin_page_answers
            .push_back(PluginPageAnswer {
                request_id: envelope.request_id(),
                outcome: match response.outcome() {
                    fb::PluginPageOutcome::Done => PluginPageOutcome::Done,
                    fb::PluginPageOutcome::Refused => PluginPageOutcome::Refused,
                    fb::PluginPageOutcome::Uncertain => PluginPageOutcome::Uncertain,
                    _ => return Err(WireError::Enumeration),
                },
                message: message.to_owned(),
            });
        Ok(None)
    }

    pub fn take_plugin_page_answer(&mut self) -> Option<PluginPageAnswer> {
        self.pending_plugin_page_answers.pop_front()
    }
}

#[cfg(test)]
#[path = "plugin_pages_tests.rs"]
mod tests;

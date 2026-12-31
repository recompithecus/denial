//! Buttons Settings presses on a plugin's page (`settings.plugins.act`).
//! Settings asks over the control socket, the shell hands the press to the
//! plugin that owns the page, and the plugin's answer goes back to Settings.
//! What a press does is the plugin's own: nothing here repeats one.

use std::sync::mpsc::SyncSender;
use std::time::{Duration, Instant};

use serde::Deserialize;
use serde_json::{Value, json};
use smithay::reexports::calloop::channel;
use tracing::warn;

use super::flutter_runtime::FlutterRuntime;
use super::output_control::{
    ControlEvent, OutputControlFailure, SettingsControlCommand, SettingsReply, error_response,
    parse_settings_params, queue_settings_within,
};
use super::runtime_state::RuntimeState;

pub const MAX_ID_BYTES: usize = 256;
pub const MAX_MESSAGE_BYTES: usize = 2048;
/// More than one Settings window can wait for.
const MAX_WAITING: usize = 16;
/// A plugin may ask a service on the network before it answers a press.
const PRESS_TIMEOUT: Duration = Duration::from_secs(60);
/// Settings has given up by then.
const FORGET_AFTER: Duration = PRESS_TIMEOUT.saturating_add(Duration::from_secs(5));
/// Settings reads the pages every two seconds while one shows. The shell
/// hears of it often enough to know that somebody looks.
const READ_NOTICE_INTERVAL: Duration = Duration::from_secs(5);

/// One press of a button on a plugin's page.
#[derive(Clone, Debug, Deserialize, Eq, PartialEq)]
#[serde(deny_unknown_fields)]
pub struct PluginPagePress {
    pub page: String,
    pub row: String,
    pub action: String,
    /// Settings makes it once for each press or confirmation and sends it
    /// again on a retry: a lowercase UUID v4.
    #[serde(rename = "requestId")]
    pub request_id: String,
}

impl PluginPagePress {
    pub fn valid(&self) -> bool {
        [&self.page, &self.row, &self.action].iter().all(|id| {
            !id.is_empty() && id.len() <= MAX_ID_BYTES && !id.chars().any(char::is_control)
        }) && is_lowercase_uuid_v4(&self.request_id)
    }
}

fn is_lowercase_uuid_v4(text: &str) -> bool {
    let bytes = text.as_bytes();
    bytes.len() == 36
        && bytes.iter().enumerate().all(|(at, byte)| match at {
            8 | 13 | 18 | 23 => *byte == b'-',
            14 => *byte == b'4',
            19 => matches!(byte, b'8' | b'9' | b'a' | b'b'),
            _ => matches!(byte, b'0'..=b'9' | b'a'..=b'f'),
        })
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum PluginPageOutcome {
    Done,
    Refused,
    Uncertain,
}

impl PluginPageOutcome {
    const fn name(self) -> &'static str {
        match self {
            Self::Done => "done",
            Self::Refused => "refused",
            Self::Uncertain => "uncertain",
        }
    }
}

/// What the plugin said to the press sent under `request_id`.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct PluginPageAnswer {
    pub request_id: u64,
    pub outcome: PluginPageOutcome,
    pub message: String,
}

#[derive(Debug)]
struct Waiting {
    request_id: u64,
    reply: SyncSender<SettingsReply>,
    since: Instant,
}

/// Presses whose plugin has not answered yet.
#[derive(Debug, Default)]
pub struct PluginPagePresses {
    waiting: Vec<Waiting>,
    last_request_id: u64,
    read_noticed: Option<Instant>,
}

impl PluginPagePresses {
    /// Keeps `reply` until the plugin answers, and names the request; or
    /// hands it back when too many wait.
    fn wait(
        &mut self,
        reply: SyncSender<SettingsReply>,
        now: Instant,
    ) -> Result<u64, SyncSender<SettingsReply>> {
        self.waiting
            .retain(|waiting| now.duration_since(waiting.since) < FORGET_AFTER);
        if self.waiting.len() >= MAX_WAITING {
            return Err(reply);
        }
        self.last_request_id += 1;
        self.waiting.push(Waiting {
            request_id: self.last_request_id,
            reply,
            since: now,
        });
        Ok(self.last_request_id)
    }

    fn take(&mut self, request_id: u64) -> Option<SyncSender<SettingsReply>> {
        let at = self
            .waiting
            .iter()
            .position(|waiting| waiting.request_id == request_id)?;
        Some(self.waiting.swap_remove(at).reply)
    }

    pub fn answer(&mut self, answer: PluginPageAnswer) {
        if let Some(reply) = self.take(answer.request_id) {
            let _ = reply.try_send(Ok(answer_json(&answer)));
        }
    }

    /// The shell that had the presses is gone. What its plugins did is
    /// unknown, so Settings asks again with the same id.
    pub fn abandon(&mut self) {
        for waiting in self.waiting.drain(..) {
            let _ = waiting.reply.try_send(Err(OutputControlFailure::new(
                "unavailable",
                "the shell restarted before the page answered",
            )));
        }
        self.read_noticed = None;
    }

    fn read_notice_due(&mut self, now: Instant) -> bool {
        let due = self
            .read_noticed
            .is_none_or(|noticed| now.duration_since(noticed) >= READ_NOTICE_INTERVAL);
        if due {
            self.read_noticed = Some(now);
        }
        due
    }
}

fn answer_json(answer: &PluginPageAnswer) -> Value {
    json!({ "result": answer.outcome.name(), "message": answer.message })
}

/// Answers `settings.plugins.act` on the control socket's worker: waits until
/// the plugin has answered the press in `params`.
pub(super) fn act(id: u64, params: Value, events: &channel::SyncSender<ControlEvent>) -> Value {
    match parse_settings_params::<PluginPagePress>(id, params) {
        Ok(press) if press.valid() => queue_settings_within(
            id,
            SettingsControlCommand::PressPluginPage(press),
            events,
            PRESS_TIMEOUT,
        ),
        Ok(_) => error_response(
            Some(id),
            "invalid_params",
            "page, row, action and requestId must name one press",
        ),
        Err(response) => response,
    }
}

/// Why a press cannot reach a plugin.
fn refusal(press: &PluginPagePress, pages: &[Value], locked: bool) -> Option<OutputControlFailure> {
    if locked {
        return Some(OutputControlFailure::new("locked", "the session is locked"));
    }
    let known = pages
        .iter()
        .any(|page| page["id"].as_str() == Some(press.page.as_str()));
    (!known).then(|| OutputControlFailure::new("not_found", "no running plugin has this page"))
}

/// Hands `press` to the shell. `reply` waits for the plugin's answer.
pub(super) fn press(
    runtime: &mut FlutterRuntime,
    events: &mut RuntimeState,
    press: PluginPagePress,
    reply: SyncSender<SettingsReply>,
) {
    if let Some(failure) = refusal(
        &press,
        &events.plugin_settings_pages,
        events.secure_session_locked(),
    ) {
        let _ = reply.try_send(Err(failure));
        return;
    }
    let presses = &mut events.plugin_page_presses;
    let request_id = match presses.wait(reply, Instant::now()) {
        Ok(request_id) => request_id,
        Err(reply) => {
            let _ = reply.try_send(Err(OutputControlFailure::new(
                "busy",
                "too many presses wait for their plugin",
            )));
            return;
        }
    };
    if let Err(error) = runtime.send_plugin_page_press(request_id, &press) {
        warn!(%error, "could not hand the shell a press on a plugin's page");
        if let Some(reply) = presses.take(request_id) {
            let _ = reply.try_send(Err(OutputControlFailure::new(
                "failed",
                "the shell did not take the press",
            )));
        }
    }
}

/// Settings read the pages: somebody looks at them.
pub(super) fn note_read(runtime: &mut FlutterRuntime, events: &mut RuntimeState) {
    if events.plugin_page_presses.read_notice_due(Instant::now())
        && let Err(error) = runtime.send_plugin_pages_read()
    {
        warn!(%error, "could not tell the shell that Settings reads the plugins' pages");
    }
}

#[cfg(test)]
#[path = "plugin_pages_tests.rs"]
mod tests;

//! Native clipboard history, retention, and the binary Flutter control API.
//!
//! Wayland and X11 remain the authoritative live clipboard sources. Denial
//! captures a deliberately small set of safe representations in parallel and
//! only becomes the selection owner when Flutter sets text or the user
//! explicitly activates a retained entry.

#![deny(unsafe_op_in_unsafe_fn)]
#![deny(clippy::undocumented_unsafe_blocks)]

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::fmt;
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::{SystemTime, UNIX_EPOCH};

pub const CONTROL_CHANNEL: &str = "denial/clipboard";
pub const STATE_CHANNEL: &std::ffi::CStr = c"denial/clipboard_state";

pub const MAX_REQUEST_BYTES: usize = 4096;
pub const MAX_QUERY_BYTES: usize = 256;
pub const MAX_MIME_BYTES: usize = 256;
pub const MAX_TEXT_BYTES: usize = 1024 * 1024;
pub const MAX_IMAGE_BYTES: usize = 16 * 1024 * 1024;
pub const MAX_ITEM_BYTES: usize = 24 * 1024 * 1024;
pub const MAX_HISTORY_BYTES: usize = 64 * 1024 * 1024;
pub const MAX_HISTORY_ITEMS: usize = 100;
const MAX_CAPTURE_REPRESENTATIONS: usize = 4;
const MAX_OFFERED_MIME_TYPES: usize = 256;
const MAX_SOURCE_APP_ID_BYTES: usize = 512;
const MAX_SOURCE_TITLE_BYTES: usize = 1024;
const MAX_PREVIEW_BYTES: usize = 1024;
const MAX_IMAGE_DIMENSION: u32 = 16_384;
const MAX_IMAGE_PIXELS: u64 = 64 * 1024 * 1024;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(u8)]
pub enum ClipboardOrigin {
    Wayland = 0,
    #[cfg_attr(not(feature = "xwayland"), allow(dead_code))]
    X11 = 1,
    Flutter = 2,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(u8)]
pub enum ClipboardContentKind {
    Text = 0,
    Image = 1,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct ClipboardSourceIdentity {
    pub app_id: String,
    pub title: String,
}

impl ClipboardSourceIdentity {
    pub fn bounded(app_id: impl Into<String>, title: impl Into<String>) -> Option<Self> {
        let app_id = sanitize_metadata(app_id.into(), MAX_SOURCE_APP_ID_BYTES);
        let title = sanitize_metadata(title.into(), MAX_SOURCE_TITLE_BYTES);
        if app_id.is_empty() && title.is_empty() {
            None
        } else {
            Some(Self { app_id, title })
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ClipboardSelection {
    #[cfg(feature = "xwayland")]
    Xwayland,
    History {
        item_id: u64,
    },
}

impl ClipboardSelection {
    pub fn history_item_id(self) -> Option<u64> {
        match self {
            Self::History { item_id } => Some(item_id),
            #[cfg(feature = "xwayland")]
            Self::Xwayland => None,
        }
    }

    #[cfg(feature = "xwayland")]
    pub fn is_xwayland(self) -> bool {
        self == Self::Xwayland
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct CaptureRepresentation {
    pub mime_type: String,
    pub max_bytes: usize,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct ClipboardCapturePlan {
    pub epoch: u64,
    pub representations: Vec<CaptureRepresentation>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ClipboardAction {
    Publish {
        epoch: u64,
        item_id: u64,
        paste: bool,
    },
    Clear {
        epoch: u64,
    },
    StartDrag {
        item_id: u64,
    },
}

#[derive(Clone, Debug)]
pub struct ClipboardDragPayload {
    pub item_id: u64,
    pub representations: Vec<(String, Arc<[u8]>)>,
}

#[derive(Clone, Debug)]
struct ClipboardRepresentation {
    mime_type: String,
    data: Arc<[u8]>,
    kind: ClipboardContentKind,
    dimensions: Option<(u32, u32)>,
}

#[derive(Clone, Debug)]
struct ClipboardItem {
    id: u64,
    captured_unix_ms: u64,
    origin: ClipboardOrigin,
    source: Option<ClipboardSourceIdentity>,
    representations: Vec<ClipboardRepresentation>,
    kind: ClipboardContentKind,
    byte_len: usize,
    preview: String,
    width: u32,
    height: u32,
    pinned: bool,
}

impl ClipboardItem {
    fn primary(&self) -> &ClipboardRepresentation {
        self.representations
            .first()
            .expect("clipboard items always contain a representation")
    }

    fn same_content(&self, other: &Self) -> bool {
        let left = self.primary();
        let right = other.primary();
        left.kind == right.kind && left.data.as_ref() == right.data.as_ref()
    }

    fn data(&self, mime_type: &str) -> Option<Arc<[u8]>> {
        self.representations
            .iter()
            .find(|representation| representation.mime_type.eq_ignore_ascii_case(mime_type))
            .map(|representation| Arc::clone(&representation.data))
    }

    fn text(&self) -> Option<String> {
        self.representations
            .iter()
            .filter(|representation| representation.kind == ClipboardContentKind::Text)
            .min_by_key(|representation| representation_priority(&representation.mime_type))
            .and_then(|representation| {
                std::str::from_utf8(&representation.data)
                    .ok()
                    .map(str::to_owned)
            })
    }

    fn matches(&self, folded_query: &str) -> bool {
        if folded_query.is_empty() {
            return true;
        }
        if self.preview.to_lowercase().contains(folded_query)
            || self.source.as_ref().is_some_and(|source| {
                source.app_id.to_lowercase().contains(folded_query)
                    || source.title.to_lowercase().contains(folded_query)
            })
            || self.representations.iter().any(|representation| {
                representation
                    .mime_type
                    .to_lowercase()
                    .contains(folded_query)
            })
        {
            return true;
        }
        false
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum CurrentSelection {
    None,
    External {
        epoch: u64,
        history_item_id: Option<u64>,
    },
    Managed {
        epoch: u64,
        item_id: u64,
    },
}

#[derive(Debug)]
struct PendingCapture {
    epoch: u64,
    origin: ClipboardOrigin,
    source: Option<ClipboardSourceIdentity>,
    remaining: BTreeSet<String>,
    representations: BTreeMap<String, ClipboardRepresentation>,
}

#[derive(Debug)]
struct ClipboardState {
    revision: u64,
    next_item_id: u64,
    next_epoch: u64,
    paused: bool,
    locked: bool,
    history: VecDeque<Arc<ClipboardItem>>,
    history_bytes: usize,
    current: CurrentSelection,
    managed: Option<Arc<ClipboardItem>>,
    pending_capture: Option<PendingCapture>,
    actions: VecDeque<ClipboardAction>,
}

impl Default for ClipboardState {
    fn default() -> Self {
        Self {
            revision: 1,
            next_item_id: 1,
            next_epoch: 1,
            paused: false,
            locked: false,
            history: VecDeque::new(),
            history_bytes: 0,
            current: CurrentSelection::None,
            managed: None,
            pending_capture: None,
            actions: VecDeque::new(),
        }
    }
}

impl ClipboardState {
    fn bump_revision(&mut self) {
        self.revision = self.revision.wrapping_add(1).max(1);
    }

    fn new_epoch(&mut self) -> u64 {
        let epoch = self.next_epoch;
        self.next_epoch = self.next_epoch.wrapping_add(1).max(1);
        epoch
    }

    fn new_item_id(&mut self) -> u64 {
        let id = self.next_item_id;
        self.next_item_id = self.next_item_id.wrapping_add(1).max(1);
        id
    }

    fn history_item(&self, item_id: u64) -> Option<&Arc<ClipboardItem>> {
        self.history.iter().find(|item| item.id == item_id)
    }

    fn retained_item(&self, item_id: u64) -> Option<&Arc<ClipboardItem>> {
        self.managed
            .as_ref()
            .filter(|item| item.id == item_id)
            .or_else(|| self.history_item(item_id))
    }

    fn active_history_id(&self) -> Option<u64> {
        let CurrentSelection::Managed { item_id, .. } = self.current else {
            return None;
        };
        self.history_item(item_id).map(|_| item_id)
    }

    fn recalculate_history_bytes(&mut self) {
        self.history_bytes = self.history.iter().map(|item| item.byte_len).sum();
    }

    fn enforce_limits(&mut self) {
        self.enforce_limits_to(MAX_HISTORY_ITEMS, MAX_HISTORY_BYTES);
    }

    fn enforce_limits_to(&mut self, maximum_items: usize, maximum_bytes: usize) {
        self.recalculate_history_bytes();
        while self.history.len() > maximum_items || self.history_bytes > maximum_bytes {
            // Pinning influences eviction order, but can never weaken the hard
            // memory and count ceilings. If every entry is pinned, discard the
            // oldest pinned entry rather than allowing unbounded retention.
            let index = self
                .history
                .iter()
                .rposition(|item| !item.pinned)
                .unwrap_or_else(|| self.history.len().saturating_sub(1));
            if let Some(removed) = self.history.remove(index) {
                self.history_bytes = self.history_bytes.saturating_sub(removed.byte_len);
                if let CurrentSelection::External {
                    history_item_id, ..
                } = &mut self.current
                    && *history_item_id == Some(removed.id)
                {
                    *history_item_id = None;
                }
            }
        }
    }
}

#[derive(Clone, Default)]
pub struct ClipboardManager {
    inner: Arc<Mutex<ClipboardState>>,
}

impl fmt::Debug for ClipboardManager {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let state = self.lock();
        formatter
            .debug_struct("ClipboardManager")
            .field("revision", &state.revision)
            .field("paused", &state.paused)
            .field("locked", &state.locked)
            .field("items", &state.history.len())
            .field("bytes", &state.history_bytes)
            .finish()
    }
}

impl ClipboardManager {
    fn lock(&self) -> MutexGuard<'_, ClipboardState> {
        self.inner
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    pub fn revision(&self) -> u64 {
        self.lock().revision
    }

    pub fn set_locked(&self, locked: bool) {
        let mut state = self.lock();
        if state.locked == locked {
            return;
        }
        state.locked = locked;
        state.pending_capture = None;
        state.actions.clear();
        if !locked && let CurrentSelection::Managed { epoch, item_id } = state.current {
            state.actions.push_back(ClipboardAction::Publish {
                epoch,
                item_id,
                paste: false,
            });
        }
        state.bump_revision();
    }

    pub fn observe_external_selection(
        &self,
        origin: ClipboardOrigin,
        offered_mime_types: &[String],
        source: Option<ClipboardSourceIdentity>,
    ) -> Option<ClipboardCapturePlan> {
        let mut state = self.lock();
        let epoch = state.new_epoch();
        state.actions.clear();
        state.pending_capture = None;
        state.managed = None;
        if offered_mime_types.is_empty() {
            state.current = CurrentSelection::None;
            state.bump_revision();
            return None;
        }
        state.current = CurrentSelection::External {
            epoch,
            history_item_id: None,
        };
        state.bump_revision();
        if state.locked || state.paused || is_sensitive_selection(offered_mime_types) {
            return None;
        }

        let representations = select_capture_representations(offered_mime_types);
        if representations.is_empty() {
            return None;
        }
        let remaining = representations
            .iter()
            .map(|representation| representation.mime_type.clone())
            .collect();
        state.pending_capture = Some(PendingCapture {
            epoch,
            origin,
            source,
            remaining,
            representations: BTreeMap::new(),
        });
        Some(ClipboardCapturePlan {
            epoch,
            representations,
        })
    }

    pub fn capture_is_current(&self, epoch: u64) -> bool {
        self.lock()
            .pending_capture
            .as_ref()
            .is_some_and(|capture| capture.epoch == epoch)
    }

    pub fn has_pending_capture(&self) -> bool {
        self.lock().pending_capture.is_some()
    }

    pub fn finish_capture(&self, epoch: u64, mime_type: &str, data: Option<Vec<u8>>) {
        let mut state = self.lock();
        let Some(capture) = state.pending_capture.as_mut() else {
            return;
        };
        if capture.epoch != epoch || !capture.remaining.remove(mime_type) {
            return;
        }
        if let Some(data) = data
            && let Some(representation) = validate_representation(mime_type, data)
        {
            capture
                .representations
                .insert(mime_type.to_owned(), representation);
        }
        if !capture.remaining.is_empty() {
            return;
        }
        let capture = state
            .pending_capture
            .take()
            .expect("completed clipboard capture disappeared");
        finalize_capture(&mut state, capture);
    }

    pub fn set_text(&self, text: &str) -> Result<u64, ClipboardError> {
        self.set_text_from(
            text,
            ClipboardOrigin::Flutter,
            ClipboardSourceIdentity::bounded("denial", "Denial shell"),
        )
    }

    pub fn set_text_from(
        &self,
        text: &str,
        origin: ClipboardOrigin,
        source: Option<ClipboardSourceIdentity>,
    ) -> Result<u64, ClipboardError> {
        if text.len() > MAX_TEXT_BYTES {
            return Err(ClipboardError::TooLarge);
        }
        if text.as_bytes().contains(&0) {
            return Err(ClipboardError::Unsupported);
        }
        let representation =
            validate_representation("text/plain;charset=utf-8", text.as_bytes().to_vec())
                .ok_or(ClipboardError::Unsupported)?;
        self.set_managed_representation(representation, origin, source)
    }

    pub fn set_image_png(&self, data: Vec<u8>) -> Result<u64, ClipboardError> {
        if data.len() > MAX_IMAGE_BYTES {
            return Err(ClipboardError::TooLarge);
        }
        let representation =
            validate_representation("image/png", data).ok_or(ClipboardError::Unsupported)?;
        self.set_managed_representation(
            representation,
            ClipboardOrigin::Flutter,
            ClipboardSourceIdentity::bounded("denial", "Denial screenshot"),
        )
    }

    fn set_managed_representation(
        &self,
        representation: ClipboardRepresentation,
        origin: ClipboardOrigin,
        source: Option<ClipboardSourceIdentity>,
    ) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        let item = Arc::new(item_from_representations(
            state.new_item_id(),
            origin,
            source,
            vec![representation],
            false,
        ));
        let item = if state.paused {
            item
        } else {
            insert_history_item(&mut state, item)
        };
        let item_id = item.id;
        let epoch = state.new_epoch();
        state.current = CurrentSelection::Managed { epoch, item_id };
        state.managed = Some(item);
        state.pending_capture = None;
        state.actions.clear();
        state.actions.push_back(ClipboardAction::Publish {
            epoch,
            item_id,
            paste: false,
        });
        state.bump_revision();
        Ok(item_id)
    }

    pub fn current_text(&self) -> Option<String> {
        let state = self.lock();
        if state.locked {
            return None;
        }
        match state.current {
            CurrentSelection::Managed { item_id, .. } => {
                state.retained_item(item_id).and_then(|item| item.text())
            }
            CurrentSelection::External {
                history_item_id: Some(item_id),
                ..
            } => state.history_item(item_id).and_then(|item| item.text()),
            CurrentSelection::None
            | CurrentSelection::External {
                history_item_id: None,
                ..
            } => None,
        }
    }

    pub fn has_strings(&self) -> bool {
        self.current_text().is_some()
    }

    pub fn retained_data(&self, item_id: u64, mime_type: &str) -> Option<Arc<[u8]>> {
        let state = self.lock();
        if state.locked {
            return None;
        }
        state
            .retained_item(item_id)
            .and_then(|item| item.data(mime_type))
    }

    pub fn retained_mime_types(&self, epoch: u64, item_id: u64) -> Option<Vec<String>> {
        let state = self.lock();
        if state.locked || state.current != (CurrentSelection::Managed { epoch, item_id }) {
            return None;
        }
        Some(
            state
                .retained_item(item_id)?
                .representations
                .iter()
                .map(|representation| representation.mime_type.clone())
                .collect(),
        )
    }

    pub fn drag_payload(&self, item_id: u64) -> Option<ClipboardDragPayload> {
        let state = self.lock();
        if state.locked {
            return None;
        }
        let item = state.history_item(item_id)?;
        Some(ClipboardDragPayload {
            item_id,
            representations: item
                .representations
                .iter()
                .map(|representation| {
                    (
                        representation.mime_type.clone(),
                        Arc::clone(&representation.data),
                    )
                })
                .collect(),
        })
    }

    pub fn take_actions(&self) -> Vec<ClipboardAction> {
        self.lock().actions.drain(..).collect()
    }

    pub fn state_packet(&self) -> Vec<u8> {
        encode_snapshot(&self.lock(), "")
    }

    pub fn handle_control_packet(&self, packet: &[u8]) -> Vec<u8> {
        match decode_request(packet) {
            Ok(ClipboardRequest::Snapshot { query }) => {
                let state = self.lock();
                encode_snapshot(&state, &query.to_lowercase())
            }
            Ok(ClipboardRequest::Read { item_id, mime_type }) => {
                let state = self.lock();
                if state.locked {
                    return encode_error(ClipboardError::Locked);
                }
                let Some(item) = state.history_item(item_id) else {
                    return encode_error(ClipboardError::NotFound);
                };
                let Some(data) = item.data(&mime_type) else {
                    return encode_error(ClipboardError::Unsupported);
                };
                drop(state);
                encode_data(item_id, &mime_type, &data)
            }
            Ok(ClipboardRequest::Activate { item_id }) => {
                self.activate(item_id).map_or_else(encode_error, encode_ack)
            }
            Ok(ClipboardRequest::SetPinned { item_id, pinned }) => self
                .set_pinned(item_id, pinned)
                .map_or_else(encode_error, encode_ack),
            Ok(ClipboardRequest::Delete { item_id }) => {
                self.delete(item_id).map_or_else(encode_error, encode_ack)
            }
            Ok(ClipboardRequest::Clear) => self.clear().map_or_else(encode_error, encode_ack),
            Ok(ClipboardRequest::SetPaused { paused }) => self
                .set_paused(paused)
                .map_or_else(encode_error, encode_ack),
            Ok(ClipboardRequest::StartDrag { item_id }) => self
                .start_drag(item_id)
                .map_or_else(encode_error, encode_ack),
            Ok(ClipboardRequest::ReplaceImage { item_id, path }) => {
                match self.replace_image_file(item_id, &path) {
                    Ok(new_id) => encode_replaced(self.revision(), new_id),
                    Err(error) => encode_error(error),
                }
            }
            Err(error) => encode_error(error),
        }
    }

    fn activate(&self, item_id: u64) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        let item = Arc::clone(
            state
                .history_item(item_id)
                .ok_or(ClipboardError::NotFound)?,
        );
        let epoch = state.new_epoch();
        state.current = CurrentSelection::Managed { epoch, item_id };
        state.managed = Some(item);
        state.pending_capture = None;
        state.actions.clear();
        state.actions.push_back(ClipboardAction::Publish {
            epoch,
            item_id,
            paste: true,
        });
        state.bump_revision();
        Ok(state.revision)
    }

    fn set_pinned(&self, item_id: u64, pinned: bool) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        let index = state
            .history
            .iter()
            .position(|item| item.id == item_id)
            .ok_or(ClipboardError::NotFound)?;
        if state.history[index].pinned == pinned {
            return Ok(state.revision);
        }
        let mut item = (*state.history[index]).clone();
        item.pinned = pinned;
        state.history[index] = Arc::new(item);
        if state
            .managed
            .as_ref()
            .is_some_and(|managed| managed.id == item_id)
        {
            state.managed = Some(Arc::clone(&state.history[index]));
        }
        state.bump_revision();
        Ok(state.revision)
    }

    fn delete(&self, item_id: u64) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        let index = state
            .history
            .iter()
            .position(|item| item.id == item_id)
            .ok_or(ClipboardError::NotFound)?;
        let removed = state
            .history
            .remove(index)
            .expect("located clipboard entry disappeared");
        state.history_bytes = state.history_bytes.saturating_sub(removed.byte_len);
        match &mut state.current {
            CurrentSelection::Managed {
                item_id: active_id, ..
            } if *active_id == item_id => {
                let epoch = state.new_epoch();
                state.current = CurrentSelection::None;
                state.managed = None;
                state.actions.clear();
                state.actions.push_back(ClipboardAction::Clear { epoch });
            }
            CurrentSelection::External {
                history_item_id, ..
            } if *history_item_id == Some(item_id) => {
                *history_item_id = None;
            }
            _ => {}
        }
        state.bump_revision();
        Ok(state.revision)
    }

    fn clear(&self) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        state.history.retain(|item| item.pinned);
        state.recalculate_history_bytes();
        state.pending_capture = None;
        match state.current {
            CurrentSelection::Managed { item_id, .. } if state.history_item(item_id).is_some() => {
                let retained_item = state.history_item(item_id).cloned();
                state.managed = retained_item;
            }
            CurrentSelection::Managed { .. } => {
                let epoch = state.new_epoch();
                state.current = CurrentSelection::None;
                state.managed = None;
                state.actions.clear();
                state.actions.push_back(ClipboardAction::Clear { epoch });
            }
            CurrentSelection::External {
                epoch,
                history_item_id,
            } => {
                let retained_item_id =
                    history_item_id.filter(|item_id| state.history_item(*item_id).is_some());
                state.current = CurrentSelection::External {
                    epoch,
                    history_item_id: retained_item_id,
                };
                state.managed = None;
            }
            CurrentSelection::None => {
                state.managed = None;
            }
        }
        state.bump_revision();
        Ok(state.revision)
    }

    fn set_paused(&self, paused: bool) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        if state.paused == paused {
            return Ok(state.revision);
        }
        state.paused = paused;
        if paused {
            state.pending_capture = None;
        }
        state.bump_revision();
        Ok(state.revision)
    }

    fn start_drag(&self, item_id: u64) -> Result<u64, ClipboardError> {
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        if state.history_item(item_id).is_none() {
            return Err(ClipboardError::NotFound);
        }
        state
            .actions
            .push_back(ClipboardAction::StartDrag { item_id });
        Ok(state.revision)
    }
}

fn finalize_capture(state: &mut ClipboardState, capture: PendingCapture) {
    if state.locked
        || state.paused
        || !matches!(
            state.current,
            CurrentSelection::External { epoch, .. } if epoch == capture.epoch
        )
        || capture.representations.is_empty()
    {
        return;
    }
    let mut representations = capture.representations.into_values().collect::<Vec<_>>();
    representations
        .sort_by_key(|representation| representation_priority(&representation.mime_type));
    let mut retained_bytes = 0usize;
    representations.retain(|representation| {
        let Some(next) = retained_bytes.checked_add(representation.data.len()) else {
            return false;
        };
        if next > MAX_ITEM_BYTES {
            return false;
        }
        retained_bytes = next;
        true
    });
    if representations.is_empty() {
        return;
    }

    let candidate_id = state.new_item_id();
    let mut item = item_from_representations(
        candidate_id,
        capture.origin,
        capture.source,
        representations,
        false,
    );
    let item_id = if let Some(previous) = state
        .history
        .pop_front_if(|previous| previous.same_content(&item))
    {
        state.history_bytes = state.history_bytes.saturating_sub(previous.byte_len);
        item.id = previous.id;
        item.pinned = previous.pinned;
        let item_id = item.id;
        state.history.push_front(Arc::new(item));
        item_id
    } else {
        let item_id = item.id;
        state.history.push_front(Arc::new(item));
        item_id
    };
    state.enforce_limits();
    let retained = state.history_item(item_id).is_some();
    if let CurrentSelection::External {
        epoch,
        history_item_id,
    } = &mut state.current
        && *epoch == capture.epoch
    {
        *history_item_id = retained.then_some(item_id);
    }
    state.bump_revision();
}

fn insert_history_item(
    state: &mut ClipboardState,
    mut item: Arc<ClipboardItem>,
) -> Arc<ClipboardItem> {
    if let Some(previous) = state
        .history
        .pop_front_if(|previous| previous.same_content(&item))
    {
        state.history_bytes = state.history_bytes.saturating_sub(previous.byte_len);
        let mut replacement = (*item).clone();
        replacement.id = previous.id;
        replacement.pinned = previous.pinned;
        item = Arc::new(replacement);
    }
    state.history.push_front(Arc::clone(&item));
    state.enforce_limits();
    item
}

fn item_from_representations(
    id: u64,
    origin: ClipboardOrigin,
    source: Option<ClipboardSourceIdentity>,
    representations: Vec<ClipboardRepresentation>,
    pinned: bool,
) -> ClipboardItem {
    let byte_len = representations
        .iter()
        .map(|representation| representation.data.len())
        .sum();
    let primary = representations
        .first()
        .expect("clipboard item needs a representation");
    let kind = primary.kind;
    let (width, height) = primary.dimensions.unwrap_or((0, 0));
    let preview = representations
        .iter()
        .find(|representation| representation.kind == ClipboardContentKind::Text)
        .and_then(|representation| std::str::from_utf8(&representation.data).ok())
        .map(text_preview)
        .unwrap_or_default();
    ClipboardItem {
        id,
        captured_unix_ms: SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis()
            .try_into()
            .unwrap_or(u64::MAX),
        origin,
        source,
        representations,
        kind,
        byte_len,
        preview,
        width,
        height,
        pinned,
    }
}

pub fn is_sensitive_selection_mime_types(mime_types: &[String]) -> bool {
    is_sensitive_selection(mime_types)
}

fn is_sensitive_selection(mime_types: &[String]) -> bool {
    mime_types.iter().any(|mime_type| {
        let base = mime_type.split(';').next().unwrap_or(mime_type).trim();
        base.eq_ignore_ascii_case("x-kde-passwordmanagerhint")
            || base.eq_ignore_ascii_case("application/x-password")
            || base.eq_ignore_ascii_case("org.freedesktop.portal.secret")
    })
}

fn select_capture_representations(offered: &[String]) -> Vec<CaptureRepresentation> {
    let mut safe = offered
        .iter()
        .take(MAX_OFFERED_MIME_TYPES)
        .filter(|mime_type| {
            !mime_type.is_empty()
                && mime_type.len() <= MAX_MIME_BYTES
                && mime_type.is_ascii()
                && !mime_type.bytes().any(|byte| byte.is_ascii_control())
        })
        .filter_map(|mime_type| mime_kind(mime_type).map(|kind| (mime_type.clone(), kind)))
        .collect::<Vec<_>>();
    safe.sort_by_key(|(mime_type, _)| representation_priority(mime_type));

    let mut selected = Vec::with_capacity(MAX_CAPTURE_REPRESENTATIONS);
    let mut keys = BTreeSet::new();
    let mut image_selected = false;
    for (mime_type, kind) in safe {
        let key = mime_type.to_ascii_lowercase();
        if !keys.insert(key) || (kind == ClipboardContentKind::Image && image_selected) {
            continue;
        }
        image_selected |= kind == ClipboardContentKind::Image;
        selected.push(CaptureRepresentation {
            max_bytes: match kind {
                ClipboardContentKind::Text => MAX_TEXT_BYTES,
                ClipboardContentKind::Image => MAX_IMAGE_BYTES,
            },
            mime_type,
        });
        if selected.len() == MAX_CAPTURE_REPRESENTATIONS {
            break;
        }
    }
    selected
}

fn representation_priority(mime_type: &str) -> u8 {
    let mime_type = mime_type.to_ascii_lowercase();
    match mime_type.as_str() {
        "image/png" => 0,
        "image/webp" => 1,
        "image/jpeg" | "image/jpg" => 2,
        "text/plain;charset=utf-8" | "text/plain;charset=utf8" => 3,
        "text/plain" => 4,
        "text/uri-list" => 5,
        value if value.starts_with("text/plain;") => 6,
        _ => u8::MAX,
    }
}

fn mime_kind(mime_type: &str) -> Option<ClipboardContentKind> {
    let mime_type = mime_type.trim().to_ascii_lowercase();
    if mime_type == "text/plain"
        || mime_type.starts_with("text/plain;")
        || mime_type == "text/uri-list"
    {
        Some(ClipboardContentKind::Text)
    } else if matches!(
        mime_type.as_str(),
        "image/png" | "image/webp" | "image/jpeg" | "image/jpg"
    ) {
        Some(ClipboardContentKind::Image)
    } else {
        None
    }
}

fn validate_representation(mime_type: &str, data: Vec<u8>) -> Option<ClipboardRepresentation> {
    let kind = mime_kind(mime_type)?;
    let limit = match kind {
        ClipboardContentKind::Text => MAX_TEXT_BYTES,
        ClipboardContentKind::Image => MAX_IMAGE_BYTES,
    };
    if data.len() > limit {
        return None;
    }
    let dimensions = match kind {
        ClipboardContentKind::Text => {
            std::str::from_utf8(&data).ok()?;
            if data.contains(&0) {
                return None;
            }
            None
        }
        ClipboardContentKind::Image => validate_image(mime_type, &data),
    };
    if kind == ClipboardContentKind::Image && dimensions.is_none() {
        return None;
    }
    Some(ClipboardRepresentation {
        mime_type: mime_type.to_owned(),
        data: data.into(),
        kind,
        dimensions,
    })
}

fn text_preview(text: &str) -> String {
    let mut output = String::new();
    let mut separating = false;
    for character in text.trim().chars() {
        if character.is_whitespace() {
            separating = !output.is_empty();
            continue;
        }
        if separating {
            if output.len() + 1 > MAX_PREVIEW_BYTES {
                break;
            }
            output.push(' ');
            separating = false;
        }
        if output.len() + character.len_utf8() > MAX_PREVIEW_BYTES {
            break;
        }
        output.push(character);
    }
    output
}

fn sanitize_metadata(mut value: String, max_bytes: usize) -> String {
    value.retain(|character| !character.is_control());
    let value = value.trim();
    if value.len() <= max_bytes {
        return value.to_owned();
    }
    let mut end = max_bytes;
    while !value.is_char_boundary(end) {
        end -= 1;
    }
    value[..end].trim().to_owned()
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ClipboardError {
    BadRequest,
    NotFound,
    Locked,
    TooLarge,
    Unsupported,
}

impl ClipboardError {
    fn status(self) -> u8 {
        match self {
            Self::BadRequest => STATUS_BAD_REQUEST,
            Self::NotFound => STATUS_NOT_FOUND,
            Self::Locked => STATUS_LOCKED,
            Self::TooLarge => STATUS_TOO_LARGE,
            Self::Unsupported => STATUS_UNSUPPORTED,
        }
    }

    fn message(self) -> &'static str {
        match self {
            Self::BadRequest => "Malformed clipboard request",
            Self::NotFound => "Clipboard entry not found",
            Self::Locked => "Clipboard history is unavailable while locked",
            Self::TooLarge => "Clipboard payload exceeds its limit",
            Self::Unsupported => "Clipboard representation is unsupported",
        }
    }
}

mod image;
mod replace;
mod wire;

use image::*;
pub use replace::MAX_PATH_BYTES;
use wire::*;

#[cfg(test)]
mod replace_tests;
#[cfg(test)]
mod tests;

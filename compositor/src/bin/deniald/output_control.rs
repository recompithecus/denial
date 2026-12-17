//! Versioned, compositor-owned control IPC.
//!
//! The socket carries output transactions and shell-independent Flutter UI
//! lifecycle/recovery commands. It deliberately exposes Denial's own model
//! instead of impersonating another compositor. Clients connect to
//! `DENIAL_SOCKET` and send one newline-delimited JSON request. Ordinary
//! commands receive one response and close; explicit subscriptions remain
//! open and receive revisioned snapshots as state changes.

use std::collections::BTreeMap;
use std::error::Error;
use std::ffi::OsString;
use std::fs::{self, DirBuilder, Permissions};
use std::io::{self, BufRead, BufReader, Read, Write};
use std::net::Shutdown;
use std::os::fd::AsRawFd;
use std::os::unix::fs::{DirBuilderExt, FileTypeExt, MetadataExt, PermissionsExt};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, Condvar, Mutex, OnceLock, PoisonError, RwLock, mpsc};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use smithay::reexports::calloop::channel::{Channel, SyncSender, sync_channel};
use tracing::{info, warn};

use super::output_topology::ScrollingLayoutAxis;
use super::ui_development::{
    CommandKind as UiDevelopmentCommandKind, UiDevelopmentCommand, UiDevelopmentState,
};
use super::{
    gamma_control::SoftwareDimmingRequest,
    native_shortcut::ShortcutBinding,
    settings::{ColorChange, ColorSettings, KeyboardSettings, MouseSettings, TouchpadSettings},
    system_controls::{AudioRequest, BrightnessRequest, FlashlightRequest},
};

pub(super) const PROTOCOL_VERSION: u32 = 1;

const SOCKET_DIRECTORY: &str = "denial";
const SOCKET_FILE: &str = "control.sock";
const EVENT_QUEUE_CAPACITY: usize = 8;
const MAX_CLIENT_WORKERS: usize = 32;
const MAX_REQUEST_BYTES: usize = 256 * 1024;
const CLIENT_IO_TIMEOUT: Duration = Duration::from_secs(3);
const APPLY_TIMEOUT: Duration = Duration::from_secs(15);
const SHELL_COMMAND_TIMEOUT: Duration = Duration::from_secs(5);
const SETTINGS_COMMAND_TIMEOUT: Duration = Duration::from_secs(5);
const SYSTEM_CONTROL_TIMEOUT: Duration = Duration::from_secs(5);
const UI_COMMAND_TIMEOUT: Duration = Duration::from_secs(5);

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
pub(super) struct OutputControlCapabilities {
    pub(super) apply: bool,
    pub(super) enable: bool,
    pub(super) position: bool,
    pub(super) mode: bool,
    pub(super) scale: bool,
    pub(super) transform: bool,
    pub(super) scrolling_layout_axis: bool,
    pub(super) adaptive_sync: bool,
    pub(super) dpms: bool,
    pub(super) mirror: bool,
    pub(super) ten_bit: bool,
    pub(super) persistent: bool,
}

impl Default for OutputControlCapabilities {
    fn default() -> Self {
        Self {
            apply: true,
            enable: true,
            position: true,
            mode: true,
            scale: true,
            transform: true,
            scrolling_layout_axis: true,
            adaptive_sync: true,
            dpms: true,
            mirror: false,
            ten_bit: false,
            persistent: false,
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
pub(super) struct OutputControlMode {
    pub(super) width: u32,
    pub(super) height: u32,
    pub(super) refresh_millihz: u32,
    pub(super) preferred: bool,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
pub(super) struct RequestedOutputMode {
    pub(super) width: u32,
    pub(super) height: u32,
    pub(super) refresh_millihz: u32,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
pub(super) enum OutputTransformName {
    #[serde(rename = "normal")]
    Normal,
    #[serde(rename = "90")]
    Rotate90,
    #[serde(rename = "180")]
    Rotate180,
    #[serde(rename = "270")]
    Rotate270,
    #[serde(rename = "flipped")]
    Flipped,
    #[serde(rename = "flipped-90")]
    Flipped90,
    #[serde(rename = "flipped-180")]
    Flipped180,
    #[serde(rename = "flipped-270")]
    Flipped270,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub(super) struct OutputControlOutput {
    pub(super) monitor_id: i64,
    pub(super) name: String,
    pub(super) description: String,
    pub(super) connected: bool,
    pub(super) enabled: bool,
    pub(super) powered: bool,
    pub(super) x: i32,
    pub(super) y: i32,
    pub(super) logical_width: u32,
    pub(super) logical_height: u32,
    pub(super) physical_width_mm: Option<u32>,
    pub(super) physical_height_mm: Option<u32>,
    pub(super) scale: f64,
    pub(super) transform: OutputTransformName,
    pub(super) scrolling_layout_axis: ScrollingLayoutAxis,
    pub(super) adaptive_sync_supported: bool,
    pub(super) adaptive_sync: bool,
    pub(super) current_mode: Option<OutputControlMode>,
    pub(super) modes: Vec<OutputControlMode>,
}

#[derive(Clone, Debug, PartialEq)]
pub(super) struct OutputControlState {
    pub(super) capabilities: OutputControlCapabilities,
    pub(super) primary_output: Option<String>,
    pub(super) outputs: Vec<OutputControlOutput>,
    pub(super) pending_confirmation: Option<OutputControlConfirmation>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
pub(super) struct OutputControlConfirmation {
    pub(super) token: u64,
    pub(super) deadline_unix_milliseconds: u64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub(super) struct OutputControlSnapshot {
    pub(super) serial: u64,
    pub(super) capabilities: OutputControlCapabilities,
    pub(super) primary_output: Option<String>,
    pub(super) outputs: Vec<OutputControlOutput>,
    pub(super) pending_confirmation: Option<OutputControlConfirmation>,
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize)]
struct SettingsDocumentSnapshot {
    revision: u64,
    document: String,
}

/// The shared settings document, and a wake pipe per streaming subscriber.
#[derive(Clone)]
struct SettingsDocumentPublisher {
    state: Arc<Mutex<SettingsDocumentState>>,
}

struct SettingsDocumentState {
    snapshot: SettingsDocumentSnapshot,
    subscribers: Vec<UnixStream>,
}

impl SettingsDocumentPublisher {
    fn new(revision: u64, document: String) -> Self {
        Self {
            state: Arc::new(Mutex::new(SettingsDocumentState {
                snapshot: SettingsDocumentSnapshot { revision, document },
                subscribers: Vec::new(),
            })),
        }
    }

    fn lock(&self) -> std::sync::MutexGuard<'_, SettingsDocumentState> {
        self.state
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    fn snapshot(&self) -> SettingsDocumentSnapshot {
        self.lock().snapshot.clone()
    }

    fn revision(&self) -> u64 {
        self.lock().snapshot.revision
    }

    /// A pipe that turns readable after each publication and at shutdown.
    /// It closes the subscription when dropped.
    fn subscribe(&self) -> io::Result<UnixStream> {
        let (sender, receiver) = UnixStream::pair()?;
        sender.set_nonblocking(true)?;
        receiver.set_nonblocking(true)?;
        let mut state = self.lock();
        // A spare wake costs the others one snapshot check, and it drops the
        // pipes of subscribers that left since the last publication.
        wake_subscribers(&mut state.subscribers);
        state.subscribers.push(sender);
        Ok(receiver)
    }

    fn publish(&self, revision: u64, document: String) -> bool {
        let mut state = self.lock();
        if revision <= state.snapshot.revision {
            return false;
        }
        state.snapshot = SettingsDocumentSnapshot { revision, document };
        wake_subscribers(&mut state.subscribers);
        true
    }

    fn wake_all(&self) {
        wake_subscribers(&mut self.lock().subscribers);
    }
}

/// A full pipe already holds a wake; a closed one lost its subscriber.
fn wake_subscribers(subscribers: &mut Vec<UnixStream>) {
    subscribers.retain(|mut subscriber| match subscriber.write(&[1]) {
        Ok(_) => true,
        Err(error) => error.kind() == io::ErrorKind::WouldBlock,
    });
}

struct ActiveControlClient {
    count: Arc<AtomicUsize>,
}

impl ActiveControlClient {
    fn acquire(count: &Arc<AtomicUsize>) -> Option<Self> {
        count
            .fetch_update(Ordering::AcqRel, Ordering::Acquire, |active| {
                (active < MAX_CLIENT_WORKERS).then_some(active + 1)
            })
            .ok()?;
        Some(Self {
            count: Arc::clone(count),
        })
    }
}

impl Drop for ActiveControlClient {
    fn drop(&mut self) {
        self.count.fetch_sub(1, Ordering::AcqRel);
    }
}

impl OutputControlSnapshot {
    fn new(state: OutputControlState) -> Self {
        Self {
            serial: initial_serial(),
            capabilities: state.capabilities,
            primary_output: state.primary_output,
            outputs: state.outputs,
            pending_confirmation: state.pending_confirmation,
        }
    }

    fn same_state(&self, state: &OutputControlState) -> bool {
        self.capabilities == state.capabilities
            && self.primary_output == state.primary_output
            && self.outputs == state.outputs
            && self.pending_confirmation == state.pending_confirmation
    }
}

// Output-control identifiers cross a JSON boundary into Dart. Keep them in
// the integer range that every JSON consumer, including JavaScript-backed
// Dart runtimes, can represent exactly.
const MAX_EXACT_JSON_INTEGER: u64 = (1_u64 << 53) - 1;

fn initial_serial() -> u64 {
    let wall_clock = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_nanos() as u64)
        .unwrap_or_default();
    let mixed = wall_clock
        .rotate_left(17)
        .wrapping_add(u64::from(std::process::id()));
    mixed % MAX_EXACT_JSON_INTEGER + 1
}

pub(super) fn next_serial(serial: u64) -> u64 {
    if serial >= MAX_EXACT_JSON_INTEGER {
        1
    } else {
        serial + 1
    }
}

fn is_wallpaper_layer(
    kind: super::wire::WindowContentKind,
    size: (f64, f64),
    output_size: Option<(u32, u32)>,
) -> bool {
    use super::wire::WindowContentKind;
    match kind {
        WindowContentKind::LayerShellBackground => true,
        // Bottom-layer docks are not wallpapers. Only output-sized clients
        // belong here. Surface coordinates are local, not desktop coordinates.
        WindowContentKind::LayerShellBottom => output_size.is_some_and(|(width, height)| {
            width > 0 && height > 0 && size.0 >= f64::from(width) && size.1 >= f64::from(height)
        }),
        _ => false,
    }
}

#[cfg(test)]
mod wallpaper_status_tests {
    use super::is_wallpaper_layer;
    use crate::wire::WindowContentKind::*;

    #[test]
    fn wallpapers_exclude_docks_and_fullscreen_application_windows() {
        let output = Some((1920, 1080));
        assert!(is_wallpaper_layer(
            LayerShellBackground,
            (1920.0, 1080.0),
            output
        ));
        assert!(is_wallpaper_layer(
            LayerShellBottom,
            (1920.0, 1080.0),
            output
        ));
        assert!(!is_wallpaper_layer(
            LayerShellBottom,
            (1920.0, 48.0),
            output
        ));
        assert!(!is_wallpaper_layer(SurfaceTree, (1920.0, 1080.0), output));
        assert!(!is_wallpaper_layer(
            LayerShellOverlay,
            (1920.0, 1080.0),
            output
        ));
        assert!(!is_wallpaper_layer(
            LayerShellBottom,
            (1920.0, 1080.0),
            None
        ));
    }
}

/// A mapped desktop background supplied by a Wayland client. This can be a
/// still-image client too; the protocol deliberately does not claim animation.
#[derive(Clone, Debug, Eq, PartialEq, Serialize)]
struct WallpaperSurface {
    monitor_id: i64,
    app_id: String,
}

#[derive(Clone)]
pub(super) struct OutputControlPublisher {
    snapshot: Arc<RwLock<OutputControlSnapshot>>,
    settings_documents: SettingsDocumentPublisher,
    wallpaper: Arc<RwLock<Option<Vec<WallpaperSurface>>>>,
    wallpaper_published: Arc<AtomicBool>,
}

impl OutputControlPublisher {
    fn with_settings(
        initial: OutputControlState,
        settings_revision: u64,
        settings_document: String,
    ) -> Self {
        Self {
            snapshot: Arc::new(RwLock::new(OutputControlSnapshot::new(initial))),
            wallpaper: Arc::new(RwLock::new(None)),
            wallpaper_published: Arc::new(AtomicBool::new(false)),
            settings_documents: SettingsDocumentPublisher::new(
                settings_revision,
                settings_document,
            ),
        }
    }

    pub(super) fn snapshot(&self) -> OutputControlSnapshot {
        self.snapshot
            .read()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
            .clone()
    }

    pub(super) fn publish(&self, state: OutputControlState) -> OutputControlSnapshot {
        let mut snapshot = self
            .snapshot
            .write()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        if !snapshot.same_state(&state) {
            snapshot.serial = next_serial(snapshot.serial);
            snapshot.capabilities = state.capabilities;
            snapshot.primary_output = state.primary_output;
            snapshot.outputs = state.outputs;
            snapshot.pending_confirmation = state.pending_confirmation;
            self.wallpaper_published.store(false, Ordering::Release);
        }
        snapshot.clone()
    }

    pub(super) fn has_published_wallpaper(&self) -> bool {
        self.wallpaper_published.load(Ordering::Acquire)
    }

    pub(super) fn publish_if_dirty<E>(
        &self,
        dirty: &mut bool,
        build_state: impl FnOnce() -> Result<OutputControlState, E>,
    ) -> Result<Option<OutputControlSnapshot>, E> {
        if !*dirty {
            return Ok(None);
        }
        let snapshot = self.publish(build_state()?);
        *dirty = false;
        Ok(Some(snapshot))
    }

    /// Metadata only: never copy or capture wallpaper pixels for Settings.
    pub(super) fn publish_wallpaper(&self, windows: &[super::wire::WindowDescription]) {
        let has_wallpaper_candidate = windows.iter().any(|window| {
            matches!(
                window.content_kind,
                super::wire::WindowContentKind::LayerShellBackground
                    | super::wire::WindowContentKind::LayerShellBottom
            )
        });
        if !has_wallpaper_candidate {
            let already_empty = self
                .wallpaper
                .read()
                .unwrap_or_else(|poisoned| poisoned.into_inner())
                .as_deref()
                .is_some_and(|surfaces| surfaces.is_empty());
            if !already_empty {
                *self
                    .wallpaper
                    .write()
                    .unwrap_or_else(|poisoned| poisoned.into_inner()) = Some(Vec::new());
            }
            self.wallpaper_published.store(true, Ordering::Release);
            return;
        }
        let outputs = self
            .snapshot
            .read()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        let matching = |window: &&super::wire::WindowDescription| {
            let output_size = outputs
                .outputs
                .iter()
                .find(|output| output.monitor_id == window.monitor_id)
                .map(|output| (output.logical_width, output.logical_height));
            is_wallpaper_layer(
                window.content_kind,
                (window.surface_width, window.surface_height),
                output_size,
            ) && !window.minimized
                && window.opacity > 0.0
        };
        {
            let current = self
                .wallpaper
                .read()
                .unwrap_or_else(|poisoned| poisoned.into_inner());
            if let Some(existing) = current.as_deref() {
                let mut next = windows.iter().filter(&matching);
                let unchanged = existing.iter().all(|surface| {
                    next.next().is_some_and(|window| {
                        window.monitor_id == surface.monitor_id && window.app_id == surface.app_id
                    })
                }) && next.next().is_none();
                if unchanged {
                    self.wallpaper_published.store(true, Ordering::Release);
                    return;
                }
            }
        }
        let surfaces: Vec<WallpaperSurface> = windows
            .iter()
            .filter(&matching)
            .map(|window| WallpaperSurface {
                monitor_id: window.monitor_id,
                app_id: window.app_id.clone(),
            })
            .collect();
        drop(outputs);
        *self
            .wallpaper
            .write()
            .unwrap_or_else(|poisoned| poisoned.into_inner()) = Some(surfaces);
        self.wallpaper_published.store(true, Ordering::Release);
    }

    fn wallpaper_status(&self) -> Value {
        let surfaces = self
            .wallpaper
            .read()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        json!({"available": surfaces.is_some(), "surfaces": surfaces.as_deref().unwrap_or_default()})
    }

    pub(super) fn settings_document_revision(&self) -> u64 {
        self.settings_documents.revision()
    }

    pub(super) fn publish_settings_document(&self, revision: u64, document: String) -> bool {
        self.settings_documents.publish(revision, document)
    }
}

#[derive(Clone, Debug, Deserialize, PartialEq)]
pub(super) struct RequestedOutput {
    pub(super) name: String,
    pub(super) enabled: bool,
    pub(super) powered: bool,
    pub(super) x: i32,
    pub(super) y: i32,
    pub(super) mode: RequestedOutputMode,
    pub(super) scale: f64,
    pub(super) transform: OutputTransformName,
    #[serde(default)]
    pub(super) scrolling_layout_axis: Option<ScrollingLayoutAxis>,
    pub(super) adaptive_sync: bool,
}

#[derive(Clone, Debug, Deserialize, PartialEq)]
pub(super) struct ApplyOutputConfiguration {
    pub(super) serial: u64,
    #[serde(default)]
    pub(super) primary_output: Option<String>,
    #[serde(default)]
    pub(super) persistent: bool,
    #[serde(default)]
    pub(super) confirmation_timeout_milliseconds: Option<u64>,
    pub(super) outputs: Vec<RequestedOutput>,
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize)]
pub(super) struct OutputControlFailure {
    pub(super) code: String,
    pub(super) message: String,
}

impl OutputControlFailure {
    pub(super) fn new(code: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            code: code.into(),
            message: message.into(),
        }
    }
}

pub(super) type ApplyOutputReply = Result<OutputControlSnapshot, OutputControlFailure>;

#[derive(Debug)]
pub(super) struct PendingOutputApply {
    pub(super) configuration: ApplyOutputConfiguration,
    reply: mpsc::SyncSender<ApplyOutputReply>,
}

impl PendingOutputApply {
    pub(super) fn reply(self, result: ApplyOutputReply) {
        let _ = self.reply.send(result);
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum OutputConfirmationAction {
    Keep,
    Rollback,
}

pub(super) type OutputConfirmationReply = Result<(), OutputControlFailure>;

#[derive(Debug)]
pub(super) struct PendingOutputConfirmation {
    pub(super) token: u64,
    pub(super) action: OutputConfirmationAction,
    reply: mpsc::SyncSender<OutputConfirmationReply>,
}

impl PendingOutputConfirmation {
    pub(super) fn reply(self, result: OutputConfirmationReply) {
        let _ = self.reply.send(result);
    }
}

pub(super) type UiDevelopmentReply = Result<UiDevelopmentState, OutputControlFailure>;

#[derive(Debug)]
pub(super) struct PendingUiDevelopment {
    pub(super) command: UiDevelopmentCommand,
    reply: mpsc::SyncSender<UiDevelopmentReply>,
}

impl PendingUiDevelopment {
    pub(super) fn reply(self, result: UiDevelopmentReply) {
        let _ = self.reply.send(result);
    }
}

pub(super) type ShellControlReply = Result<(), OutputControlFailure>;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum ShellControlCommand {
    OpenWallpaper,
    EditLockScreen,
}

#[derive(Debug)]
pub(super) struct PendingShellControl {
    pub(super) command: ShellControlCommand,
    reply: mpsc::SyncSender<ShellControlReply>,
}

impl PendingShellControl {
    pub(super) fn reply(self, result: ShellControlReply) {
        let _ = self.reply.send(result);
    }
}

pub(super) type SettingsReply = Result<Value, OutputControlFailure>;

#[derive(Debug)]
pub(super) enum SettingsControlCommand {
    ReadDocument,
    WriteDocument {
        expected_revision: u64,
        document: String,
    },
    ReadKeyboard,
    WriteKeyboard {
        expected_revision: u64,
        keyboard: KeyboardSettings,
    },
    ReadInputDevices,
    WriteTouchpad {
        expected_revision: u64,
        touchpad: TouchpadSettings,
    },
    WriteMouse {
        expected_revision: u64,
        mouse: MouseSettings,
    },
    ReadPluginPages,
    ReadShortcuts,
    ValidateShortcut {
        shortcut: ShortcutBinding,
        existing_shortcut: Option<String>,
    },
    AddShortcut {
        expected_revision: u64,
        shortcut: ShortcutBinding,
    },
    UpdateShortcut {
        expected_revision: u64,
        existing_shortcut: String,
        shortcut: ShortcutBinding,
    },
    RemoveShortcut {
        expected_revision: u64,
        shortcut: String,
    },
    RestoreShortcuts {
        expected_revision: u64,
    },
}

#[derive(Debug)]
pub(super) struct PendingSettingsControl {
    pub(super) command: SettingsControlCommand,
    reply: mpsc::SyncSender<SettingsReply>,
}

impl PendingSettingsControl {
    pub(super) fn into_parts(self) -> (SettingsControlCommand, mpsc::SyncSender<SettingsReply>) {
        (self.command, self.reply)
    }
}

pub(super) type SystemControlReply = Result<Value, OutputControlFailure>;
pub(super) type SystemControlReplySender = mpsc::SyncSender<SystemControlReply>;

#[derive(Debug)]
pub(super) enum SystemControlCommand {
    Audio(AudioRequest),
    Brightness(BrightnessRequest),
    Flashlight(FlashlightRequest),
}

#[derive(Debug)]
pub(super) struct PendingSystemControl {
    pub(super) command: SystemControlCommand,
    reply: SystemControlReplySender,
}

#[derive(Debug)]
pub(super) struct PendingSoftwareDimming {
    pub(super) command: SoftwareDimmingRequest,
    reply: SystemControlReplySender,
}

impl PendingSoftwareDimming {
    pub(super) fn into_parts(self) -> (SoftwareDimmingRequest, SystemControlReplySender) {
        (self.command, self.reply)
    }
}

impl PendingSystemControl {
    pub(super) fn into_parts(self) -> (SystemControlCommand, SystemControlReplySender) {
        (self.command, self.reply)
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum SystemControlWaitKind {
    AudioLevel,
    AudioStreams,
    AudioDevices,
    Brightness(i64),
    Flashlight,
}

#[derive(Debug)]
pub(super) struct PendingSystemControlWait {
    pub(super) kind: SystemControlWaitKind,
    pub(super) reply: SystemControlReplySender,
    expires_at: Instant,
}

impl PendingSystemControlWait {
    pub(super) fn new(kind: SystemControlWaitKind, reply: SystemControlReplySender) -> Self {
        Self {
            kind,
            reply,
            expires_at: Instant::now() + SYSTEM_CONTROL_TIMEOUT,
        }
    }

    pub(super) fn expired(&self, now: Instant) -> bool {
        self.expires_at <= now
    }

    pub(super) const fn expires_at(&self) -> Instant {
        self.expires_at
    }
}

#[derive(Debug)]
pub(super) enum ControlEvent {
    Windows(mpsc::SyncSender<windows::Snapshot>),
    OutputApply(PendingOutputApply),
    OutputConfirmation(PendingOutputConfirmation),
    Shell(PendingShellControl),
    Settings(PendingSettingsControl),
    SystemControl(PendingSystemControl),
    SoftwareDimming(PendingSoftwareDimming),
    UiDevelopment(PendingUiDevelopment),
    /// Something every output shows changed outside the scene.
    RepaintOutputs,
    /// Output pools must be rebuilt for the same displays.
    RebuildOutputs,
    /// Every output's gamma LUT is composed again (the correction switch
    /// turns ICC calibration curves on or off).
    ReapplyGamma,
    /// An app's look changed: its windows are sampled again.
    RepaintApp(String),
    /// `holder` holds the built-in panels at `millihertz` while they switch
    /// to it without a modeset, or lets go (None). `owner` is the process
    /// that asked, as a pidfd: its hold ends when it does.
    RefreshHold {
        holder: String,
        millihertz: Option<u32>,
        owner: Option<std::os::fd::OwnedFd>,
    },
    /// A display color change to keep for the next start.
    SaveColor(ColorChange),
    /// Show the color tuning editor.
    OpenColorTuning,
    /// Show it again once the shell restarted for the desktop look.
    ReopenColorTuning,
}

#[derive(Debug, Deserialize)]
struct RefreshHoldParams {
    holder: String,
    #[serde(default)]
    millihertz: Option<u32>,
}

#[derive(Debug, Deserialize)]
struct RequestEnvelope {
    version: u32,
    id: u64,
    method: String,
    #[serde(default)]
    params: Value,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct UiWorkspaceParams {
    path: PathBuf,
}

#[path = "output_control/color.rs"]
mod color;
pub(super) use color::restore_color;

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct UiAutoReloadParams {
    enabled: bool,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct OutputConfirmationParams {
    token: u64,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct SettingsDocumentWriteParams {
    expected_revision: u64,
    document: String,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct KeyboardWriteParams {
    expected_revision: u64,
    keyboard: KeyboardSettings,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct TouchpadWriteParams {
    expected_revision: u64,
    touchpad: TouchpadSettings,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct MouseWriteParams {
    expected_revision: u64,
    mouse: MouseSettings,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct ShortcutValidationParams {
    shortcut: ShortcutBinding,
    #[serde(default)]
    existing_shortcut: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct ShortcutWriteParams {
    expected_revision: u64,
    shortcut: ShortcutBinding,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct ShortcutUpdateParams {
    expected_revision: u64,
    existing_shortcut: String,
    shortcut: ShortcutBinding,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct ShortcutRemoveParams {
    expected_revision: u64,
    shortcut: String,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct RevisionParams {
    expected_revision: u64,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct AudioLevelParams {
    percent: u8,
    #[serde(default)]
    request_serial: u32,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct AudioStreamLevelParams {
    stream_id: u32,
    percent: u8,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct AudioDeviceParams {
    name: String,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct BrightnessParams {
    monitor_id: i64,
    connector: String,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct BrightnessLevelParams {
    monitor_id: i64,
    connector: String,
    percent: u8,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct FlashlightSetParams {
    on: bool,
    percent: Option<u8>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct SoftwareDimmingParams {
    monitor_id: i64,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct SoftwareDimmingLevelParams {
    monitor_id: i64,
    percent: u8,
}

pub(super) struct OutputControlServer {
    socket_path: PathBuf,
    socket_device: u64,
    socket_inode: u64,
    publisher: OutputControlPublisher,
    stopping: Arc<AtomicBool>,
    shutdown: UnixStream,
    worker: Option<JoinHandle<()>>,
}

impl OutputControlServer {
    pub(super) fn start(
        initial: OutputControlState,
        settings_revision: u64,
        settings_document: String,
    ) -> Result<(Self, Channel<ControlEvent>), Box<dyn Error>> {
        let path = default_socket_path()?;
        Self::start_at_with_settings(path, initial, settings_revision, settings_document)
    }

    fn start_at_with_settings(
        socket_path: PathBuf,
        initial: OutputControlState,
        settings_revision: u64,
        settings_document: String,
    ) -> Result<(Self, Channel<ControlEvent>), Box<dyn Error>> {
        prepare_socket_path(&socket_path)?;
        let listener = UnixListener::bind(&socket_path)?;
        fs::set_permissions(&socket_path, Permissions::from_mode(0o600))?;
        let metadata = fs::symlink_metadata(&socket_path)?;
        listener.set_nonblocking(true)?;

        let publisher =
            OutputControlPublisher::with_settings(initial, settings_revision, settings_document);
        let worker_publisher = publisher.clone();
        let stopping = Arc::new(AtomicBool::new(false));
        let worker_stopping = Arc::clone(&stopping);
        let (shutdown, worker_shutdown) = UnixStream::pair()?;
        let (events, source) = sync_channel(EVENT_QUEUE_CAPACITY);
        let worker = thread::Builder::new()
            .name("denial-control".into())
            .spawn(move || {
                crate::cpu_scheduling::normalize_current_worker("output-control");
                serve(
                    listener,
                    worker_shutdown,
                    worker_publisher,
                    events,
                    worker_stopping,
                );
            })?;

        info!(
            path = %socket_path.display(),
            protocol_version = PROTOCOL_VERSION,
            "Denial control socket listening"
        );
        Ok((
            Self {
                socket_path,
                socket_device: metadata.dev(),
                socket_inode: metadata.ino(),
                publisher,
                stopping,
                shutdown,
                worker: Some(worker),
            },
            source,
        ))
    }

    pub(super) fn socket_path(&self) -> &Path {
        &self.socket_path
    }

    pub(super) fn socket_path_os_string(&self) -> OsString {
        self.socket_path.as_os_str().to_os_string()
    }

    pub(super) fn publisher(&self) -> OutputControlPublisher {
        self.publisher.clone()
    }
}

impl Drop for OutputControlServer {
    fn drop(&mut self) {
        self.stopping.store(true, Ordering::Release);
        self.publisher.settings_documents.wake_all();
        let _ = self.shutdown.shutdown(Shutdown::Both);
        if let Some(worker) = self.worker.take()
            && worker.join().is_err()
        {
            warn!("Denial control worker panicked during shutdown");
        }
        let owned_socket = fs::symlink_metadata(&self.socket_path)
            .ok()
            .is_some_and(|metadata| {
                metadata.file_type().is_socket()
                    && metadata.dev() == self.socket_device
                    && metadata.ino() == self.socket_inode
            });
        if !owned_socket {
            return;
        }
        match fs::remove_file(&self.socket_path) {
            Ok(()) => {}
            Err(error) if error.kind() == io::ErrorKind::NotFound => {}
            Err(error) => warn!(
                path = %self.socket_path.display(),
                %error,
                "could not remove Denial control socket"
            ),
        }
    }
}

fn default_socket_path() -> Result<PathBuf, Box<dyn Error>> {
    let runtime = std::env::var_os("XDG_RUNTIME_DIR")
        .ok_or("XDG_RUNTIME_DIR is required for Denial control")?;
    let runtime = PathBuf::from(runtime);
    if !runtime.is_absolute() {
        return Err("XDG_RUNTIME_DIR must be an absolute path".into());
    }
    let directory = runtime.join(SOCKET_DIRECTORY);
    match fs::symlink_metadata(&directory) {
        Ok(metadata) if metadata.file_type().is_dir() => {
            fs::set_permissions(&directory, Permissions::from_mode(0o700))?;
        }
        Ok(_) => {
            return Err(format!("{} exists but is not a directory", directory.display()).into());
        }
        Err(error) if error.kind() == io::ErrorKind::NotFound => {
            DirBuilder::new().mode(0o700).create(&directory)?;
        }
        Err(error) => return Err(error.into()),
    }
    Ok(directory.join(SOCKET_FILE))
}

fn prepare_socket_path(path: &Path) -> Result<(), Box<dyn Error>> {
    let metadata = match fs::symlink_metadata(path) {
        Ok(metadata) => metadata,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(()),
        Err(error) => return Err(error.into()),
    };
    if !metadata.file_type().is_socket() {
        return Err(format!(
            "refusing to replace non-socket Denial control path {}",
            path.display()
        )
        .into());
    }

    match UnixStream::connect(path) {
        Ok(_) => Err(format!(
            "another Denial control server is already listening at {}",
            path.display()
        )
        .into()),
        Err(error)
            if matches!(
                error.kind(),
                io::ErrorKind::ConnectionRefused | io::ErrorKind::NotFound
            ) =>
        {
            fs::remove_file(path)?;
            Ok(())
        }
        Err(error) => Err(format!(
            "could not determine whether {} is stale: {error}",
            path.display()
        )
        .into()),
    }
}

fn serve(
    listener: UnixListener,
    shutdown: UnixStream,
    publisher: OutputControlPublisher,
    events: SyncSender<ControlEvent>,
    stopping: Arc<AtomicBool>,
) {
    let active_clients = Arc::new(AtomicUsize::new(0));
    let mut poll_fds = [
        libc::pollfd {
            fd: listener.as_raw_fd(),
            events: libc::POLLIN,
            revents: 0,
        },
        libc::pollfd {
            fd: shutdown.as_raw_fd(),
            events: libc::POLLIN,
            revents: 0,
        },
    ];
    while !stopping.load(Ordering::Acquire) {
        // SAFETY: `poll_fds` points to two initialized pollfd values whose
        // backing listener and shutdown stream remain alive for this loop.
        let ready =
            unsafe { libc::poll(poll_fds.as_mut_ptr(), poll_fds.len() as libc::nfds_t, -1) };
        if ready < 0 {
            let error = io::Error::last_os_error();
            if error.kind() == io::ErrorKind::Interrupted {
                continue;
            }
            warn!(%error, "Denial control listener poll failed");
            break;
        }
        if poll_fds[1].revents != 0 || stopping.load(Ordering::Acquire) {
            break;
        }
        if poll_fds[0].revents == 0 {
            continue;
        }
        match listener.accept() {
            Ok((stream, _)) => {
                let Some(client_slot) = ActiveControlClient::acquire(&active_clients) else {
                    let _ = stream.shutdown(Shutdown::Both);
                    continue;
                };
                let connection_publisher = publisher.clone();
                let connection_events = events.clone();
                let connection_stopping = Arc::clone(&stopping);
                let spawn = thread::Builder::new()
                    .name("denial-control-client".into())
                    .spawn(move || {
                        crate::cpu_scheduling::normalize_current_worker("control-client");
                        let _client_slot = client_slot;
                        let result = handle_connection(
                            stream,
                            &connection_publisher,
                            &connection_events,
                            &connection_stopping,
                        );
                        if let Err(error) = result {
                            warn!(%error, "Denial control client request failed");
                        }
                    });
                if let Err(error) = spawn {
                    warn!(%error, "could not start Denial control client worker");
                }
            }
            Err(error) if error.kind() == io::ErrorKind::WouldBlock => {}
            Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
            Err(error) => {
                warn!(%error, "Denial control listener failed");
                break;
            }
        }
    }
}

/// A pidfd of the process on the other end of `stream`, which becomes
/// readable once that process exits.
fn peer_pidfd(stream: &UnixStream) -> Option<std::os::fd::OwnedFd> {
    use std::os::fd::FromRawFd;
    let mut credentials = libc::ucred {
        pid: 0,
        uid: 0,
        gid: 0,
    };
    let mut length = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: credentials and length are valid for the call and sized for
    // SO_PEERCRED.
    let result = unsafe {
        libc::getsockopt(
            stream.as_raw_fd(),
            libc::SOL_SOCKET,
            libc::SO_PEERCRED,
            (&raw mut credentials).cast(),
            &raw mut length,
        )
    };
    if result != 0 || credentials.pid <= 0 {
        return None;
    }
    // SAFETY: pidfd_open takes a pid and flags and returns a new descriptor.
    let fd = unsafe { libc::syscall(libc::SYS_pidfd_open, credentials.pid, 0) };
    // SAFETY: the kernel just returned this descriptor, owned from here.
    (fd >= 0).then(|| unsafe { std::os::fd::OwnedFd::from_raw_fd(fd as libc::c_int) })
}

#[path = "output_control/dispatch.rs"]
mod dispatch;
#[path = "output_control/windows.rs"]
pub(crate) mod windows;
use dispatch::handle_connection;

fn read_request(stream: &UnixStream) -> io::Result<RequestEnvelope> {
    let mut reader = BufReader::new(stream);
    let mut bytes = Vec::new();
    let read = reader
        .by_ref()
        .take((MAX_REQUEST_BYTES + 1) as u64)
        .read_until(b'\n', &mut bytes)?;
    if read == 0 {
        return Err(io::Error::new(
            io::ErrorKind::UnexpectedEof,
            "empty request",
        ));
    }
    if bytes.len() > MAX_REQUEST_BYTES {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "request exceeds the 256 KiB limit",
        ));
    }
    while matches!(bytes.last(), Some(b'\n' | b'\r')) {
        bytes.pop();
    }
    serde_json::from_slice(&bytes)
        .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))
}

fn success_response(id: u64, result: impl Serialize) -> Value {
    json!({
        "version": PROTOCOL_VERSION,
        "id": id,
        "ok": true,
        "result": result,
    })
}

fn error_response(id: Option<u64>, code: &str, message: impl Into<String>) -> Value {
    json!({
        "version": PROTOCOL_VERSION,
        "id": id,
        "ok": false,
        "error": {
            "code": code,
            "message": message.into(),
        },
    })
}

fn stream_settings_documents(
    stream: &mut UnixStream,
    request_id: u64,
    publisher: &OutputControlPublisher,
    stopping: &AtomicBool,
) -> io::Result<()> {
    // Subscribe before the first snapshot so no publication falls between.
    let mut wake = publisher.settings_documents.subscribe()?;
    let initial = publisher.settings_documents.snapshot();
    write_response(stream, &success_response(request_id, &initial))?;
    let mut revision = initial.revision;
    loop {
        let snapshot = publisher.settings_documents.snapshot();
        if snapshot.revision > revision {
            write_response(stream, &success_response(request_id, &snapshot))?;
            revision = snapshot.revision;
        }
        if stopping.load(Ordering::Acquire) || !wait_for_publication(stream, &mut wake)? {
            return Ok(());
        }
    }
}

/// Sleeps until the next publication or shutdown wake. False once the client
/// has hung up; anything it sends while subscribed is ignored.
fn wait_for_publication(stream: &UnixStream, wake: &mut UnixStream) -> io::Result<bool> {
    let mut poll_fds = [
        libc::pollfd {
            fd: stream.as_raw_fd(),
            events: libc::POLLRDHUP,
            revents: 0,
        },
        libc::pollfd {
            fd: wake.as_raw_fd(),
            events: libc::POLLIN,
            revents: 0,
        },
    ];
    loop {
        // SAFETY: `poll_fds` points to two initialized pollfd values whose
        // client stream and wake pipe outlive this call.
        let ready =
            unsafe { libc::poll(poll_fds.as_mut_ptr(), poll_fds.len() as libc::nfds_t, -1) };
        if ready >= 0 {
            break;
        }
        let error = io::Error::last_os_error();
        if error.kind() != io::ErrorKind::Interrupted {
            return Err(error);
        }
    }
    if poll_fds[0].revents != 0 {
        return Ok(false);
    }
    let mut drained = [0_u8; 64];
    loop {
        match wake.read(&mut drained) {
            Ok(0) => return Ok(false),
            Ok(_) => {}
            Err(error) if error.kind() == io::ErrorKind::WouldBlock => return Ok(true),
            Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
            Err(error) => return Err(error),
        }
    }
}

fn write_response(stream: &mut UnixStream, response: &Value) -> io::Result<()> {
    serde_json::to_writer(&mut *stream, response)?;
    stream.write_all(b"\n")?;
    stream.flush()
}

fn unknown_method(request: RequestEnvelope) -> Value {
    error_response(
        Some(request.id),
        "unknown_method",
        format!("unknown Denial control method {:?}", request.method),
    )
}

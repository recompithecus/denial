//! Generic compositor-issued exact frame grants.
//!
//! This protocol does not create a new kind of window. It only constrains
//! when a buffer commit on an ordinary `wl_surface` is eligible to enter the
//! existing scene and KMS pipeline.

use std::collections::{HashMap, HashSet};
use std::sync::{
    Arc, Mutex,
    atomic::{AtomicU8, AtomicU64, Ordering},
};
use std::time::{Duration, Instant};

use denial_core::topology::OutputId;
use smithay::output::Output;
use smithay::reexports::wayland_server::backend::{ClientId, GlobalId, ObjectId};
use smithay::reexports::wayland_server::protocol::{wl_output::WlOutput, wl_surface::WlSurface};
use smithay::reexports::wayland_server::{
    Client, DataInit, Dispatch, DisplayHandle, GlobalDispatch, New, Resource,
};
use smithay::wayland::compositor::with_states;
use smithay::wayland::compositor::{Blocker, BlockerState};
use smithay::wayland::seat::WaylandFocus;
use tracing::{debug, info, warn};

use super::super::frame_scheduler::FrameTick;
use super::{RuntimeState, WaylandFrontend};

pub mod protocol {
    pub mod server {
        #![allow(
            dead_code,
            non_camel_case_types,
            non_upper_case_globals,
            non_snake_case,
            unused_imports,
            unused_unsafe,
            unused_variables,
            clippy::all,
            missing_docs
        )]

        use wayland_server;
        use wayland_server::protocol::*;

        pub mod __interfaces {
            use wayland_server::backend as wayland_backend;
            use wayland_server::protocol::__interfaces::*;
            wayland_scanner::generate_interfaces!("protocol/denial-frame-timeline-v1.xml");
        }
        use self::__interfaces::*;

        wayland_scanner::generate_server_code!("protocol/denial-frame-timeline-v1.xml");
    }
}

use protocol::server::{
    denial_frame_timeline_manager_v1::{self, DenialFrameTimelineManagerV1},
    denial_output_frame_timeline_v1::{self, DenialOutputFrameTimelineV1},
    denial_surface_frame_timeline_v1::{self, DenialSurfaceFrameTimelineV1},
};

const MAX_LIVE_GRANTS: usize = 64;

#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
struct FrameToken {
    epoch: u64,
    sequence: u64,
}

#[derive(Clone, Debug)]
struct GrantRecord {
    output: OutputId,
    latch_output_sequence: u64,
    latch_deadline: Instant,
    /// The subscription whose buffer is on a direct plane, and that buffer's
    /// latch for this grant (`direct_latch`).
    direct: Option<(ObjectId, Instant)>,
    ready_commits: u32,
    missed_commits: u32,
    configure_discards: u32,
}

/// A buffer on a direct plane needs nothing rendered: it makes a flip until
/// the commit for that flip enters KMS, the submit lead before it. That is
/// the latch of its grant, by rule, and what the grant tells its client.
fn direct_latch(flip: Instant, submit_lead: Duration) -> Instant {
    flip.checked_sub(submit_lead).unwrap_or(flip)
}

/// The tick of the game's grant passed without a frame to render, and its
/// buffer can still make that tick's flip. The game's next grant stays here
/// until that buffer is rendered or its latch passes. Other subscriptions
/// keep their normal phase.
#[derive(Debug)]
struct OpenDirectSlot {
    tick: FrameTick,
    /// The latch: the tick's flip less the submit lead.
    until: Instant,
    previous: FrameToken,
    subscription: ObjectId,
    successor: GrantEvent,
}

#[derive(Clone, Copy, Debug)]
struct GrantEvent {
    token: FrameToken,
    latch: Duration,
    target: Duration,
    period: Duration,
}

impl GrantEvent {
    fn send(self, subscription: &mut OutputSubscription) {
        let (epoch_hi, epoch_lo) = split_u64(self.token.epoch);
        let (sequence_hi, sequence_lo) = split_u64(self.token.sequence);
        let (latch_hi, latch_lo) = split_u64(self.latch.as_secs());
        let (target_hi, target_lo) = split_u64(self.target.as_secs());
        let (period_hi, period_lo) =
            split_u64(u64::try_from(self.period.as_nanos()).unwrap_or(u64::MAX));
        subscription.resource.grant(
            epoch_hi,
            epoch_lo,
            sequence_hi,
            sequence_lo,
            latch_hi,
            latch_lo,
            self.latch.subsec_nanos(),
            target_hi,
            target_lo,
            self.target.subsec_nanos(),
            period_hi,
            period_lo,
        );
        subscription.grants.insert(self.token);
    }
}

#[derive(Clone, Copy, Debug)]
enum FrameTerminal {
    Presented,
    IntentionallySkipped,
    MissedDeadline,
    DiscardedByConfigure,
    AbortedByEpoch,
    AbortedByDisarm,
}

impl FrameTerminal {
    const fn name(self) -> &'static str {
        match self {
            Self::Presented => "presented",
            Self::IntentionallySkipped => "intentionally_skipped",
            Self::MissedDeadline => "missed_deadline",
            Self::DiscardedByConfigure => "discarded_by_configure",
            Self::AbortedByEpoch => "aborted_by_epoch",
            Self::AbortedByDisarm => "aborted_by_disarm",
        }
    }
}

#[derive(Debug)]
struct OutputSubscription {
    resource: DenialOutputFrameTimelineV1,
    output: Option<OutputId>,
    active: bool,
    announced_epoch: Option<u64>,
    grants: HashSet<FrameToken>,
}

#[derive(Clone, Copy, Debug)]
struct OutputCadence {
    sequence: u64,
    nominal_interval: Duration,
}

/// One output's current epoch. Epoch values come from one counter, so a value
/// names exactly one output generation; sequences are global as well.
#[derive(Debug)]
struct OutputEpoch {
    epoch: u64,
    guard: Arc<AtomicU64>,
}

#[derive(Debug)]
pub(super) struct FrameTimelineManager {
    _global: GlobalId,
    last_epoch: u64,
    next_sequence: u64,
    subscriptions: HashMap<ObjectId, OutputSubscription>,
    grants: HashMap<FrameToken, GrantRecord>,
    cadence: HashMap<OutputId, OutputCadence>,
    epochs: HashMap<OutputId, OutputEpoch>,
    /// The rates each output switches between without a modeset (mHz, the
    /// user's first); only outputs with more than one.
    refresh_rates: HashMap<OutputId, Vec<u32>>,
    /// The frame rate each surface's content is made at (mHz).
    frame_rates: HashMap<ObjectId, (WlSurface, u32)>,
    /// Window surfaces whose clients take a CPU floor (`cpu_floor`), by
    /// surface.
    cpu_floors: HashMap<ObjectId, CpuFloorTarget>,
    /// The window surface that has keyboard focus, and the process that
    /// owns its window.
    focused_root: Option<WlSurface>,
    focused_pid: Option<libc::pid_t>,
    cpu_floors_checked: Option<Instant>,
    /// The focused fullscreen window, whose threads have the floors its
    /// frames demand (`cpu_scheduling::game_started`).
    game: Option<GameWindow>,
    next_game: u64,
    open_direct: Option<OpenDirectSlot>,
    expired_tokens_scratch: Vec<FrameToken>,
}

/// How often the CPU floors follow focus, interaction and the frames made.
const CPU_FLOOR_INTERVAL: Duration = Duration::from_millis(100);

/// A window surface whose client passes a CPU floor on to the threads that
/// make its content.
#[derive(Debug)]
struct CpuFloorTarget {
    surface: WlSurface,
    resource: DenialSurfaceFrameTimelineV1,
    sent: u32,
}

/// The focused fullscreen window.
#[derive(Debug)]
struct GameWindow {
    key: u64,
    surface: WlSurface,
    /// The timeline of a client that hands over its content's threads
    /// (frame timeline v4); none for a game Denial floors itself.
    remote: Option<DenialSurfaceFrameTimelineV1>,
    /// The surface of the window whose frames are the content: the one that
    /// made the most in the last `CONTENT_SPAN`.
    content: Option<ObjectId>,
    direct_subscription: Option<(WlSurface, ObjectId)>,
    counts: HashMap<ObjectId, u32>,
    counted_since: Instant,
    /// The output's refresh period, and the frame period the content names.
    refresh: Duration,
    rate: Option<Duration>,
}

/// How long the window's surfaces' frames are counted to tell its content.
const CONTENT_SPAN: Duration = Duration::from_secs(1);

impl FrameTimelineManager {
    pub(super) fn current_game(&self) -> Option<(&WlSurface, u64)> {
        self.game.as_ref().map(|game| (&game.surface, game.key))
    }

    pub(super) fn new(display: &DisplayHandle) -> Self {
        Self {
            _global: display.create_global::<RuntimeState, DenialFrameTimelineManagerV1, _>(4, ()),
            last_epoch: 0,
            next_sequence: 0,
            subscriptions: HashMap::new(),
            grants: HashMap::new(),
            cadence: HashMap::new(),
            epochs: HashMap::new(),
            refresh_rates: HashMap::new(),
            frame_rates: HashMap::new(),
            cpu_floors: HashMap::new(),
            focused_root: None,
            focused_pid: None,
            cpu_floors_checked: None,
            game: None,
            next_game: 1,
            open_direct: None,
            expired_tokens_scratch: Vec::new(),
        }
    }

    /// `output` switches between `rates` (mHz, the user's first) without a
    /// modeset; fewer than two means it does not switch.
    pub(super) fn set_refresh_rates(&mut self, output: OutputId, rates: Vec<u32>) {
        let rates = (rates.len() > 1).then_some(rates);
        if self.refresh_rates.get(&output) == rates.as_ref() {
            return;
        }
        let announced = rates.clone().unwrap_or_default();
        match rates {
            Some(rates) => self.refresh_rates.insert(output, rates),
            None => self.refresh_rates.remove(&output),
        };
        for subscription in self
            .subscriptions
            .values()
            .filter(|subscription| subscription.output == Some(output))
        {
            send_refresh_rates(&subscription.resource, &announced);
        }
    }

    /// Surfaces and the frame rate of their content (mHz).
    pub(super) fn frame_rates(&self) -> impl Iterator<Item = (&WlSurface, u32)> {
        self.frame_rates
            .values()
            .map(|(surface, rate)| (surface, *rate))
    }

    pub(super) fn has_frame_rates(&self) -> bool {
        !self.frame_rates.is_empty()
    }

    pub(super) fn has_active_subscription(&self) -> bool {
        self.subscriptions
            .values()
            .any(|subscription| subscription.active)
    }

    fn allocate_epoch(&mut self) -> u64 {
        self.last_epoch = self.last_epoch.wrapping_add(1).max(1);
        self.last_epoch
    }

    fn epoch(&mut self, output: OutputId) -> u64 {
        if let Some(current) = self.epochs.get(&output) {
            return current.epoch;
        }
        let epoch = self.allocate_epoch();
        self.epochs.insert(
            output,
            OutputEpoch {
                epoch,
                guard: Arc::new(AtomicU64::new(epoch)),
            },
        );
        epoch
    }

    fn current_epoch(&self, output: OutputId) -> Option<u64> {
        self.epochs.get(&output).map(|current| current.epoch)
    }

    /// Abort one output's grants and announce a new epoch to its armed
    /// subscriptions. Other outputs keep their epochs and grants.
    fn begin_new_epoch(&mut self, output: OutputId) {
        if self
            .open_direct
            .as_ref()
            .is_some_and(|s| s.tick.output == output)
        {
            self.open_direct = None;
        }
        let aborted = self
            .grants
            .iter()
            .filter_map(|(token, record)| (record.output == output).then_some(*token))
            .collect::<Vec<_>>();
        for token in aborted {
            self.finish(token, FrameTerminal::AbortedByEpoch);
        }
        let epoch = self.allocate_epoch();
        match self.epochs.get_mut(&output) {
            Some(current) => {
                current.epoch = epoch;
                current.guard.store(epoch, Ordering::Release);
            }
            None => {
                self.epochs.insert(
                    output,
                    OutputEpoch {
                        epoch,
                        guard: Arc::new(AtomicU64::new(epoch)),
                    },
                );
            }
        }
        self.cadence.remove(&output);
        let (epoch_hi, epoch_lo) = split_u64(epoch);
        for subscription in self
            .subscriptions
            .values_mut()
            .filter(|subscription| subscription.output == Some(output))
        {
            subscription.grants.clear();
            if subscription.active {
                subscription.resource.epoch(epoch_hi, epoch_lo);
                subscription.announced_epoch = Some(epoch);
            } else {
                subscription.announced_epoch = None;
            }
        }
        debug!(
            ?output,
            frame_epoch = epoch,
            frame_state = "epoch",
            "frame timeline epoch advanced"
        );
    }

    /// A timeline reset: every output starts a new epoch.
    fn reset(&mut self) {
        for output in self.epochs.keys().copied().collect::<Vec<_>>() {
            self.begin_new_epoch(output);
        }
    }

    fn register(&mut self, output: Option<OutputId>, resource: DenialOutputFrameTimelineV1) {
        if let Some(rates) = output.and_then(|output| self.refresh_rates.get(&output)) {
            send_refresh_rates(&resource, rates);
        }
        self.subscriptions.insert(
            resource.id(),
            OutputSubscription {
                resource,
                output,
                active: false,
                announced_epoch: None,
                grants: HashSet::new(),
            },
        );
    }

    fn set_active(&mut self, id: &ObjectId, active: bool) {
        if self
            .open_direct
            .as_ref()
            .is_some_and(|s| &s.subscription == id)
        {
            self.open_direct = None;
        }
        let Some(output) = self
            .subscriptions
            .get(id)
            .map(|subscription| subscription.output)
        else {
            return;
        };
        let epoch = output.filter(|_| active).map(|output| self.epoch(output));
        let Some(subscription) = self.subscriptions.get_mut(id) else {
            return;
        };
        subscription.active = active;
        subscription.announced_epoch = epoch;
        if let Some(epoch) = epoch {
            let (epoch_hi, epoch_lo) = split_u64(epoch);
            subscription.resource.epoch(epoch_hi, epoch_lo);
        }
        let released = std::mem::take(&mut subscription.grants);
        self.abort_unheld(released);
    }

    fn unregister(&mut self, id: &ObjectId) {
        if self
            .open_direct
            .as_ref()
            .is_some_and(|s| &s.subscription == id)
        {
            self.open_direct = None;
        }
        if let Some(subscription) = self.subscriptions.remove(id) {
            self.abort_unheld(subscription.grants);
        }
    }

    /// Disarming or destroying one subscription aborts the grants it held
    /// that are not latched yet and that no other armed subscription holds.
    /// No epoch ends, so the output's other subscriptions keep their grants.
    fn abort_unheld(&mut self, released: HashSet<FrameToken>) {
        for token in released {
            let held = self
                .subscriptions
                .values()
                .any(|subscription| subscription.active && subscription.grants.contains(&token));
            let latched = self.grants.get(&token).is_some_and(|record| {
                self.cadence
                    .get(&record.output)
                    .is_some_and(|cadence| cadence.sequence >= record.latch_output_sequence)
            });
            if !held && !latched {
                self.finish(token, FrameTerminal::AbortedByDisarm);
            }
        }
    }

    fn allocate_token(&mut self, output: OutputId) -> FrameToken {
        let Some(sequence) = self.next_sequence.checked_add(1) else {
            self.reset();
            self.next_sequence = 1;
            return FrameToken {
                epoch: self.epoch(output),
                sequence: 1,
            };
        };
        self.next_sequence = sequence;
        FrameToken {
            epoch: self.epoch(output),
            sequence,
        }
    }

    fn finish(&mut self, token: FrameToken, terminal: FrameTerminal) {
        let Some(record) = self.grants.remove(&token) else {
            return;
        };
        for subscription in self.subscriptions.values_mut() {
            subscription.grants.remove(&token);
        }
        debug!(
            frame_epoch = token.epoch,
            frame_sequence = token.sequence,
            ?record.output,
            output_sequence = record.latch_output_sequence,
            ready_commits = record.ready_commits,
            missed_commits = record.missed_commits,
            configure_discards = record.configure_discards,
            frame_state = terminal.name(),
            "frame grant reached exactly one terminal state"
        );
    }

    fn ready(&mut self, token: FrameToken) {
        if let Some(record) = self.grants.get_mut(&token) {
            record.ready_commits = record.ready_commits.saturating_add(1);
        }
    }

    fn missed(&mut self, token: FrameToken) {
        if let Some(record) = self.grants.get_mut(&token) {
            record.missed_commits = record.missed_commits.saturating_add(1);
        }
    }

    fn discarded_by_configure(&mut self, token: FrameToken) {
        if let Some(record) = self.grants.get_mut(&token) {
            record.configure_discards = record.configure_discards.saturating_add(1);
        }
    }

    pub(super) fn presented(&mut self, output: OutputId, output_sequence: u64) {
        let token = self.grants.iter().find_map(|(token, record)| {
            (record.output == output
                && record.latch_output_sequence == output_sequence
                && record.ready_commits != 0)
                .then_some(*token)
        });
        if let Some(token) = token {
            self.finish(token, FrameTerminal::Presented);
        }
    }

    fn reserve_commit(
        &self,
        pending: &PendingSurfaceTarget,
        direct: bool,
        now: Instant,
    ) -> Option<FrameTargetReservation> {
        let subscription = self.subscriptions.get(&pending.timeline)?;
        let grant = self.grants.get(&pending.token)?;
        if !subscription.active
            || subscription.output != pending.output
            || Some(grant.output) != pending.output
            || !subscription.grants.contains(&pending.token)
        {
            return None;
        }
        let mut deadline = grant.latch_deadline;
        if let Some((id, until)) = &grant.direct
            && direct
            && id == &pending.timeline
        {
            if self.cadence.get(&grant.output)?.sequence < grant.latch_output_sequence {
                deadline = *until;
            } else if let Some(slot) = self
                .open_direct
                .as_ref()
                .filter(|s| s.previous == pending.token)
            {
                deadline = slot.until;
            }
        }
        (now < deadline).then_some(FrameTargetReservation {
            token: pending.token,
            output: grant.output,
            deadline,
        })
    }

    fn close_direct_slot(&mut self, rendered: bool, now: Instant) -> bool {
        let Some(slot) = self.open_direct.take() else {
            return false;
        };
        if !rendered {
            let terminal = if self
                .grants
                .get(&slot.previous)
                .is_some_and(|g| g.ready_commits != 0 || g.missed_commits != 0)
            {
                FrameTerminal::MissedDeadline
            } else {
                FrameTerminal::IntentionallySkipped
            };
            self.finish(slot.previous, terminal);
        }
        // A grant whose latch has passed is never handed out.
        if self
            .grants
            .get(&slot.successor.token)
            .and_then(|grant| grant.direct.as_ref())
            .is_some_and(|(_, latch)| now < *latch)
            && let Some(sub) = self.subscriptions.get_mut(&slot.subscription)
            && sub.active
            && sub.announced_epoch == Some(slot.successor.token.epoch)
        {
            slot.successor.send(sub);
            return true;
        }
        false
    }

    fn expire_at_latch(
        &mut self,
        output: OutputId,
        output_sequence: u64,
        keep: Option<FrameToken>,
    ) {
        let mut due = std::mem::take(&mut self.expired_tokens_scratch);
        due.clear();
        due.extend(self.grants.iter().filter_map(|(token, record)| {
            (record.output == output
                && record.latch_output_sequence <= output_sequence
                && Some(*token) != keep)
                .then_some(*token)
        }));
        for token in due.drain(..) {
            let Some(record) = self.grants.get(&token) else {
                continue;
            };
            let terminal = if record.latch_output_sequence < output_sequence {
                Some(FrameTerminal::MissedDeadline)
            } else if record.ready_commits != 0 {
                None
            } else if record.missed_commits != 0 {
                Some(FrameTerminal::MissedDeadline)
            } else if record.configure_discards != 0 {
                Some(FrameTerminal::DiscardedByConfigure)
            } else {
                Some(FrameTerminal::IntentionallySkipped)
            };
            if let Some(terminal) = terminal {
                self.finish(token, terminal);
            } else {
                debug!(
                    frame_epoch = token.epoch,
                    frame_sequence = token.sequence,
                    ?output,
                    output_sequence,
                    frame_state = "latched",
                    "frame grant entered the ordinary output composition"
                );
            }
        }
        self.expired_tokens_scratch = due;
    }

    fn publish(
        &mut self,
        tick: FrameTick,
        latch: Duration,
        target: Duration,
        direct: Option<(ObjectId, Duration)>,
        unused: bool,
    ) -> usize {
        let cadence_changed = self
            .cadence
            .get(&tick.output)
            .is_some_and(|cadence| cadence_changed(*cadence, tick));
        if cadence_changed {
            self.begin_new_epoch(tick.output);
        }
        // An output or session reconfiguration can skip the timer wake.
        // Never send an older deferred grant after announcing a new one.
        if self
            .open_direct
            .as_ref()
            .is_some_and(|s| s.tick.output == tick.output)
        {
            self.close_direct_slot(false, tick.render_deadline);
        }
        self.cadence.insert(
            tick.output,
            OutputCadence {
                sequence: tick.sequence,
                nominal_interval: tick.nominal_interval,
            },
        );
        // The grant this tick latches stays open for the direct buffer when
        // the tick renders nothing: until this tick's flip less the lead.
        let previous = direct
            .as_ref()
            .filter(|_| unused && self.open_direct.is_none())
            .and_then(|(id, lead)| {
                self.grants.iter().find_map(|(token, record)| {
                    let (owner, _) = record.direct.as_ref()?;
                    (record.output == tick.output
                        && record.latch_output_sequence == tick.sequence
                        && record.ready_commits == 0
                        && record.missed_commits == 0
                        && record.configure_discards == 0
                        && owner == id
                        && self.subscriptions.get(id)?.grants.contains(token))
                    .then_some((*token, direct_latch(tick.presentation_target, *lead)))
                })
            });
        self.expire_at_latch(tick.output, tick.sequence, previous.map(|(token, _)| token));

        let Some(latch_output_sequence) = tick.sequence.checked_add(1) else {
            self.begin_new_epoch(tick.output);
            return 0;
        };
        let token = self.allocate_token(tick.output);
        // The new grant's flip is the one after this tick's.
        let flip = tick
            .presentation_target
            .checked_add(tick.nominal_interval)
            .unwrap_or(tick.presentation_target);
        self.grants.insert(
            token,
            GrantRecord {
                output: tick.output,
                latch_output_sequence,
                latch_deadline: tick.presentation_target,
                direct: direct
                    .as_ref()
                    .map(|(id, lead)| (id.clone(), direct_latch(flip, *lead))),
                ready_commits: 0,
                missed_commits: 0,
                configure_discards: 0,
            },
        );

        let event = GrantEvent {
            token,
            latch,
            target,
            period: tick.nominal_interval,
        };
        // What the direct plane's client is told: the same grant, with the
        // latch its buffer has.
        let direct = direct.map(|(id, lead)| {
            let event = GrantEvent {
                latch: target.saturating_sub(lead),
                ..event
            };
            (id, event)
        });
        let mut sent = 0usize;
        for (id, subscription) in &mut self.subscriptions {
            if !subscription.active || subscription.output != Some(tick.output) {
                continue;
            }
            if subscription.announced_epoch != Some(token.epoch) {
                let (hi, lo) = split_u64(token.epoch);
                subscription.resource.epoch(hi, lo);
                subscription.announced_epoch = Some(token.epoch);
                sent += 1;
            }
            match &direct {
                Some((owner, successor)) if id == owner => {
                    if let Some((previous, until)) = previous {
                        self.open_direct = Some(OpenDirectSlot {
                            tick,
                            until,
                            previous,
                            subscription: id.clone(),
                            successor: *successor,
                        });
                        continue;
                    }
                    successor.send(subscription);
                }
                // The client's other timelines of this output name the same
                // latch, so a client that paces its frames by one of them
                // wakes for the deadline its buffer has. Only the timeline
                // its buffer targets can fill the open slot.
                Some((owner, event)) if id.same_client_as(owner) => event.send(subscription),
                _ => event.send(subscription),
            }
            sent += 1;
        }

        if self.grants.len() > MAX_LIVE_GRANTS {
            let minimum = self
                .grants
                .keys()
                .map(|token| token.sequence)
                .min()
                .unwrap_or(0);
            if let Some(token) = self
                .grants
                .keys()
                .copied()
                .find(|token| token.sequence == minimum)
            {
                self.finish(token, FrameTerminal::AbortedByEpoch);
            }
        }

        debug!(
            frame_epoch = token.epoch,
            frame_sequence = token.sequence,
            ?tick.output,
            latch_ns = duration_nanos(latch),
            target_ns = duration_nanos(target),
            period_ns = u64::try_from(event.period.as_nanos()).unwrap_or(u64::MAX),
            frame_state = "granted",
            subscribers = sent,
            "published frame grant"
        );
        sent
    }
}

#[derive(Clone, Copy, Debug)]
pub(super) struct OutputTimelineUserData {
    _output: Option<OutputId>,
}

#[derive(Clone, Debug)]
pub(super) struct SurfaceTimelineUserData {
    surface: WlSurface,
}

#[derive(Clone, Debug)]
struct PendingSurfaceTarget {
    token: FrameToken,
    timeline: ObjectId,
    output: Option<OutputId>,
    rejection: Option<TargetRejection>,
}

#[derive(Clone, Copy, Debug)]
pub(super) struct FrameTargetReservation {
    token: FrameToken,
    output: OutputId,
    pub(super) deadline: Instant,
}

#[derive(Debug, Default)]
struct SurfaceTimelineState {
    owner: Option<ObjectId>,
    pending: Option<PendingSurfaceTarget>,
    last_consumed: Option<FrameToken>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum TargetError {
    InvalidIdentity,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum TargetRejection {
    InvalidIdentity,
    InactiveTimeline,
    WrongOutput,
    Regression,
}

impl TargetRejection {
    const fn name(self) -> &'static str {
        match self {
            Self::InvalidIdentity => "invalid_identity",
            Self::InactiveTimeline => "inactive_timeline",
            Self::WrongOutput => "wrong_output",
            Self::Regression => "target_regression",
        }
    }
}

fn lock_surface_state(
    state: &Mutex<SurfaceTimelineState>,
) -> std::sync::MutexGuard<'_, SurfaceTimelineState> {
    state
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

#[path = "frame_timeline_frontend.rs"]
mod frontend;

const DEADLINE_PENDING: u8 = 0;
const DEADLINE_READY: u8 = 1;
const DEADLINE_MISSED: u8 = 2;

/// A transaction blocker paired with the producer acquire fence. It holds the
/// commit until the race between that fence and the named compositor latch is
/// settled, so the grant records the commit as ready or missed before it
/// applies.
///
/// It never cancels the transaction. Smithay would keep a cancelled commit's
/// state cached until the surface's next applied commit and merge it there;
/// if that commit detaches the surface, or never comes, the buffer's syncobj
/// release point is never signalled and the producer stalls. A commit that
/// misses its latch, or whose epoch ends first, applies once its acquire fence
/// allows and is shown at the next opportunity.
#[derive(Clone, Debug)]
pub(super) struct FrameDeadlineBlocker {
    state: Arc<AtomicU8>,
    deadline: Instant,
    epoch_guard: Arc<AtomicU64>,
    epoch: u64,
}

impl FrameDeadlineBlocker {
    pub(super) fn new(deadline: Instant, epoch_guard: Arc<AtomicU64>, epoch: u64) -> Self {
        Self {
            state: Arc::new(AtomicU8::new(DEADLINE_PENDING)),
            deadline,
            epoch_guard,
            epoch,
        }
    }

    /// Complete the readiness race once. `Some(true)` means ready before the
    /// latch, `Some(false)` means the fence itself arrived late, and `None`
    /// means the deadline timer already made the transition.
    pub(super) fn release_if_on_time(&self, now: Instant) -> Option<bool> {
        let terminal = if now < self.deadline && self.epoch_is_current() {
            DEADLINE_READY
        } else {
            DEADLINE_MISSED
        };
        self.state
            .compare_exchange(
                DEADLINE_PENDING,
                terminal,
                Ordering::AcqRel,
                Ordering::Acquire,
            )
            .ok()
            .map(|_| terminal == DEADLINE_READY)
    }

    pub(super) fn miss_if_pending(&self) -> bool {
        self.state
            .compare_exchange(
                DEADLINE_PENDING,
                DEADLINE_MISSED,
                Ordering::AcqRel,
                Ordering::Acquire,
            )
            .is_ok()
    }

    fn epoch_is_current(&self) -> bool {
        self.epoch_guard.load(Ordering::Acquire) == self.epoch
    }
}

impl Blocker for FrameDeadlineBlocker {
    fn state(&self) -> BlockerState {
        // A grant from an ended epoch is already aborted, so its commit no
        // longer waits for the latch race.
        if self.state.load(Ordering::Acquire) == DEADLINE_PENDING && self.epoch_is_current() {
            BlockerState::Pending
        } else {
            BlockerState::Released
        }
    }
}

impl GlobalDispatch<DenialFrameTimelineManagerV1, ()> for RuntimeState {
    fn bind(
        _state: &mut Self,
        _handle: &DisplayHandle,
        _client: &Client,
        resource: New<DenialFrameTimelineManagerV1>,
        _global_data: &(),
        data_init: &mut DataInit<'_, Self>,
    ) {
        data_init.init(resource, ());
    }
}

impl Dispatch<DenialFrameTimelineManagerV1, ()> for RuntimeState {
    fn request(
        state: &mut Self,
        _client: &Client,
        _resource: &DenialFrameTimelineManagerV1,
        request: denial_frame_timeline_manager_v1::Request,
        _data: &(),
        _handle: &DisplayHandle,
        data_init: &mut DataInit<'_, Self>,
    ) {
        match request {
            denial_frame_timeline_manager_v1::Request::GetTimeline { id, output } => {
                let output_id = state
                    .wayland
                    .as_ref()
                    .and_then(|frontend| frontend.frame_timeline_output_id(&output));
                let resource = data_init.init(id, OutputTimelineUserData { _output: output_id });
                if let Some(frontend) = state.wayland.as_mut() {
                    frontend.frame_timeline.register(output_id, resource);
                }
            }
            denial_frame_timeline_manager_v1::Request::GetSurfaceTimeline { id, surface } => {
                let resource = data_init.init(
                    id,
                    SurfaceTimelineUserData {
                        surface: surface.clone(),
                    },
                );
                let result = state
                    .wayland
                    .as_mut()
                    .ok_or(TargetError::InvalidIdentity)
                    .and_then(|frontend| frontend.register_surface_timeline(&surface, &resource));
                if result.is_err() {
                    resource.post_error(
                        denial_surface_frame_timeline_v1::Error::InvalidIdentity,
                        "surface already has an exact frame timeline".to_owned(),
                    );
                } else if resource.version() >= 3
                    && smithay::wayland::compositor::get_parent(&surface).is_none()
                    && let Some(frontend) = state.wayland.as_mut()
                {
                    frontend.frame_timeline.cpu_floors.insert(
                        surface.id(),
                        CpuFloorTarget {
                            surface: surface.clone(),
                            resource,
                            sent: 0,
                        },
                    );
                }
            }
            denial_frame_timeline_manager_v1::Request::Destroy => {}
        }
    }
}

impl Dispatch<DenialOutputFrameTimelineV1, OutputTimelineUserData> for RuntimeState {
    fn request(
        state: &mut Self,
        _client: &Client,
        resource: &DenialOutputFrameTimelineV1,
        request: denial_output_frame_timeline_v1::Request,
        _data: &OutputTimelineUserData,
        _handle: &DisplayHandle,
        _data_init: &mut DataInit<'_, Self>,
    ) {
        match request {
            denial_output_frame_timeline_v1::Request::SetActive { active: 0 } => {
                if let Some(frontend) = state.wayland.as_mut() {
                    frontend.frame_timeline.set_active(&resource.id(), false);
                }
            }
            denial_output_frame_timeline_v1::Request::SetActive { active: 1 } => {
                if let Some(frontend) = state.wayland.as_mut() {
                    frontend.frame_timeline.set_active(&resource.id(), true);
                }
            }
            denial_output_frame_timeline_v1::Request::SetActive { active } => resource.post_error(
                denial_output_frame_timeline_v1::Error::InvalidActive,
                format!("invalid frame timeline active value {active}"),
            ),
            denial_output_frame_timeline_v1::Request::Destroy => {}
        }
    }

    fn destroyed(
        state: &mut Self,
        _client: ClientId,
        resource: &DenialOutputFrameTimelineV1,
        _data: &OutputTimelineUserData,
    ) {
        if let Some(frontend) = state.wayland.as_mut() {
            frontend.frame_timeline.unregister(&resource.id());
        }
    }
}

impl Dispatch<DenialSurfaceFrameTimelineV1, SurfaceTimelineUserData> for RuntimeState {
    fn request(
        state: &mut Self,
        _client: &Client,
        resource: &DenialSurfaceFrameTimelineV1,
        request: denial_surface_frame_timeline_v1::Request,
        data: &SurfaceTimelineUserData,
        _handle: &DisplayHandle,
        _data_init: &mut DataInit<'_, Self>,
    ) {
        match request {
            denial_surface_frame_timeline_v1::Request::SetTarget {
                timeline,
                epoch_hi,
                epoch_lo,
                sequence_hi,
                sequence_lo,
            } => {
                if !timeline.id().same_client_as(&resource.id()) {
                    resource.post_error(
                        denial_surface_frame_timeline_v1::Error::InvalidIdentity,
                        "frame timeline belongs to another client".to_owned(),
                    );
                    return;
                }
                let token = FrameToken {
                    epoch: join_u64(epoch_hi, epoch_lo),
                    sequence: join_u64(sequence_hi, sequence_lo),
                };
                if let Some(frontend) = state.wayland.as_mut() {
                    frontend.set_surface_target(resource, &data.surface, &timeline, token);
                } else {
                    warn!(
                        ?token,
                        "ignored frame target while Wayland frontend is unavailable"
                    );
                }
            }
            denial_surface_frame_timeline_v1::Request::SetFrameRate { millihertz } => {
                if let Some(frontend) = state.wayland.as_mut() {
                    let rates = &mut frontend.frame_timeline.frame_rates;
                    if millihertz == 0 {
                        rates.remove(&data.surface.id());
                    } else {
                        rates.insert(data.surface.id(), (data.surface.clone(), millihertz));
                    }
                    debug!(surface = ?data.surface.id(), millihertz, "surface frame rate");
                }
            }
            denial_surface_frame_timeline_v1::Request::AddContentThread { tid, counter } => {
                if let Some(key) = state
                    .wayland
                    .as_ref()
                    .and_then(|frontend| frontend.remote_game(resource))
                {
                    crate::cpu_scheduling::game_thread(key, tid, Some(counter));
                }
            }
            denial_surface_frame_timeline_v1::Request::RemoveContentThread { tid } => {
                if let Some(key) = state
                    .wayland
                    .as_ref()
                    .and_then(|frontend| frontend.remote_game(resource))
                {
                    crate::cpu_scheduling::game_thread(key, tid, None);
                }
            }
            denial_surface_frame_timeline_v1::Request::Destroy => {}
        }
    }

    fn destroyed(
        state: &mut Self,
        _client: ClientId,
        resource: &DenialSurfaceFrameTimelineV1,
        data: &SurfaceTimelineUserData,
    ) {
        if let Some(frontend) = state.wayland.as_mut() {
            frontend
                .frame_timeline
                .frame_rates
                .remove(&data.surface.id());
            frontend
                .frame_timeline
                .cpu_floors
                .retain(|_, target| target.resource != *resource);
            if frontend
                .frame_timeline
                .game
                .as_ref()
                .is_some_and(|game| game.remote.as_ref() == Some(resource))
            {
                frontend.stop_game();
            }
            frontend.unregister_surface_timeline(&data.surface, resource);
        }
    }
}

fn send_refresh_rates(resource: &DenialOutputFrameTimelineV1, rates: &[u32]) {
    if resource.version() >= 2 {
        resource.refresh_rates(rates.iter().flat_map(|rate| rate.to_ne_bytes()).collect());
    }
}

/// The window surface `surface` belongs to.
fn root_surface(surface: &WlSurface) -> WlSurface {
    let mut root = surface.clone();
    while let Some(parent) = smithay::wayland::compositor::get_parent(&root) {
        root = parent;
    }
    root
}

const fn join_u64(high: u32, low: u32) -> u64 {
    (high as u64) << 32 | low as u64
}

const fn split_u64(value: u64) -> (u32, u32) {
    ((value >> 32) as u32, value as u32)
}

/// Sequences are allocated once across all outputs, so they alone order two
/// identities, whichever outputs and epochs issued them.
fn newer(token: FrameToken, previous: FrameToken) -> bool {
    token.sequence > previous.sequence
}

fn cadence_changed(previous: OutputCadence, tick: FrameTick) -> bool {
    tick.sequence <= previous.sequence || tick.nominal_interval != previous.nominal_interval
}

fn duration_nanos(value: Duration) -> u64 {
    u64::try_from(value.as_nanos()).unwrap_or(u64::MAX)
}

#[cfg(test)]
#[path = "frame_timeline_tests.rs"]
mod tests;

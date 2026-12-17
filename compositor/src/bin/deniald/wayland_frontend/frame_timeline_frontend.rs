use super::*;

impl WaylandFrontend {
    /// The frame rates fullscreen windows' surfaces ask their outputs for
    /// (`set_frame_rate`): for each output, the highest.
    pub(crate) fn refresh_votes(&mut self) -> Vec<(OutputId, u32)> {
        if !self.frame_timeline.has_frame_rates() {
            return Vec::new();
        }
        self.frame_timeline
            .frame_rates
            .retain(|_, (surface, _)| surface.is_alive());
        let mut votes: Vec<(OutputId, u32)> = Vec::new();
        for (surface, rate) in self.frame_timeline.frame_rates() {
            let Some(output) = self.fullscreen_output_of(surface) else {
                continue;
            };
            match votes.iter_mut().find(|(id, _)| *id == output) {
                Some((_, highest)) => *highest = (*highest).max(rate),
                None => votes.push((output, rate)),
            }
        }
        votes
    }

    /// The output `surface`'s window fills as a fullscreen window, when it
    /// is one and is shown.
    pub(super) fn fullscreen_output_of(&self, surface: &WlSurface) -> Option<OutputId> {
        let root = root_surface(surface);
        let window = self
            .space
            .elements()
            .find(|window| window.wl_surface().as_deref() == Some(&root))?;
        if !self.managed_window_presentation(window).fullscreen
            || self.surface_is_minimized(&root.id())
        {
            return None;
        }
        let geometry = self.space.element_geometry(window)?;
        let center = geometry.loc + geometry.size.downscale(2).to_point();
        self.outputs
            .iter()
            .find(|entry| entry.logical_geometry.contains(center))
            .map(|entry| entry.id)
    }

    /// Keyboard focus moved to `surface`, whose window process `pid` owns,
    /// or to no client surface.
    pub(in crate::wayland_frontend) fn cpu_floor_focus(
        &mut self,
        surface: Option<&WlSurface>,
        pid: Option<libc::pid_t>,
    ) {
        self.frame_timeline.focused_root = surface.map(root_surface);
        self.frame_timeline.focused_pid = pid;
        self.frame_timeline.cpu_floors_checked = None;
    }

    /// Whether frames of the window `surface` belongs to are a game's.
    pub(in crate::wayland_frontend) fn counts_game_frames(&self, surface: &WlSurface) -> bool {
        self.frame_timeline
            .game
            .as_ref()
            .is_some_and(|game| game.surface == root_surface(surface))
    }

    /// A frame of the window `surface` belongs to is ready. Call it when the
    /// frame is ready, not when it is committed: see
    /// `count_game_frame_when_ready`.
    pub(in crate::wayland_frontend) fn count_game_frame(&mut self, surface: &WlSurface) {
        let root = root_surface(surface);
        let Some(game) = self
            .frame_timeline
            .game
            .as_mut()
            .filter(|game| game.surface == root)
        else {
            return;
        };
        let now = Instant::now();
        let id = surface.id();
        *game.counts.entry(id.clone()).or_default() += 1;
        if now.duration_since(game.counted_since) >= CONTENT_SPAN {
            game.content = game
                .counts
                .iter()
                .max_by_key(|(_, count)| **count)
                .map(|(surface, _)| surface.clone());
            game.counts.clear();
            game.counted_since = now;
        }
        let content = game.content.get_or_insert(id.clone());
        if *content == id {
            crate::cpu_scheduling::game_frame(game.key, now, game.refresh, game.rate);
        }
    }

    /// Follows which window is a game, passes a remote game's thread clamps
    /// on, and gives each window surface's client the focused application's
    /// floor while the user interacts with its window. Runs on every frame;
    /// does most of its work every `CPU_FLOOR_INTERVAL`.
    pub(crate) fn update_cpu_floors(&mut self) {
        if let Some(game) = &self.frame_timeline.game
            && let Some(resource) = &game.remote
            && let Some(floors) = crate::cpu_scheduling::game_floors(game.key)
        {
            for clamp in floors {
                resource.thread_floor(clamp.thread, clamp.floor, clamp.ceiling);
            }
        }
        let now = Instant::now();
        if self
            .frame_timeline
            .cpu_floors_checked
            .is_some_and(|checked| now.duration_since(checked) < CPU_FLOOR_INTERVAL)
        {
            return;
        }
        self.frame_timeline.cpu_floors_checked = Some(now);
        self.update_game();
        crate::cpu_scheduling::paced_content(self.frame_timeline.game.is_some());
        if self.frame_timeline.cpu_floors.is_empty() {
            return;
        }
        let Some(focused_floor) = crate::cpu_scheduling::focused_floor() else {
            return;
        };
        self.frame_timeline
            .cpu_floors
            .retain(|_, target| target.surface.is_alive() && target.resource.is_alive());
        let game = self
            .frame_timeline
            .game
            .as_ref()
            .map(|game| game.surface.clone());
        let focused = self.frame_timeline.focused_root.clone();
        for target in self.frame_timeline.cpu_floors.values_mut() {
            // A game's threads have the floors its frames demand, and input
            // that drives it never stops: interaction adds nothing.
            let floor = if focused.as_ref() == Some(&target.surface)
                && game.as_ref() != Some(&target.surface)
            {
                focused_floor
            } else {
                0
            };
            if floor != target.sent {
                target.resource.cpu_floor(floor);
                target.sent = floor;
            }
        }
    }

    /// The focused window is a game while it is fullscreen.
    pub(super) fn update_game(&mut self) {
        let candidate = self
            .frame_timeline
            .focused_root
            .clone()
            .filter(|surface| surface.is_alive())
            .and_then(|surface| {
                let output = self.fullscreen_output_of(&surface)?;
                Some((surface, output))
            });
        let Some((surface, output)) = candidate else {
            self.stop_game();
            return;
        };
        let refresh = self
            .outputs
            .iter()
            .find(|entry| entry.id == output)
            .and_then(|entry| entry.output.current_mode())
            .and_then(|mode| u64::try_from(mode.refresh).ok())
            .filter(|millihertz| *millihertz > 0)
            .map(|millihertz| Duration::from_nanos(1_000_000_000_000 / millihertz));
        // The content may name its rate on a subsurface of the window, as
        // refresh_votes counts it.
        let rate = self
            .frame_timeline
            .frame_rates()
            .filter(|(timeline, rate)| *rate > 0 && root_surface(timeline) == surface)
            .map(|(_, rate)| rate)
            .max()
            .map(|rate| Duration::from_nanos(1_000_000_000_000 / u64::from(rate)));
        let Some(refresh) = refresh else {
            self.stop_game();
            return;
        };
        if let Some(game) = self
            .frame_timeline
            .game
            .as_mut()
            .filter(|game| game.surface == surface)
        {
            game.refresh = refresh;
            game.rate = rate;
            return;
        }
        self.stop_game();
        let remote = self
            .frame_timeline
            .cpu_floors
            .get(&surface.id())
            .map(|target| target.resource.clone())
            .filter(|resource| resource.is_alive() && resource.version() >= 4);
        let pid = match remote {
            Some(_) => None,
            None => match self.frame_timeline.focused_pid {
                Some(pid) => Some(pid),
                None => return,
            },
        };
        let key = self.frame_timeline.next_game;
        self.frame_timeline.next_game += 1;
        crate::cpu_scheduling::game_started(key, pid);
        if let Some(resource) = &remote {
            resource.content_threads(1);
        }
        info!(surface = ?surface.id(), key, pid, remote = remote.is_some(), "game: fullscreen window in focus");
        self.frame_timeline.game = Some(GameWindow {
            key,
            surface,
            remote,
            content: None,
            direct_subscription: None,
            counts: HashMap::new(),
            counted_since: Instant::now(),
            refresh,
            rate,
        });
    }

    pub(super) fn stop_game(&mut self) {
        let Some(game) = self.frame_timeline.game.take() else {
            return;
        };
        crate::cpu_scheduling::game_stopped(game.key);
        if let Some(resource) = game.remote.filter(|resource| resource.is_alive()) {
            resource.content_threads(0);
        }
        info!(key = game.key, "game: window left focus or fullscreen");
    }

    /// The game whose client hands over its threads through `resource`.
    pub(super) fn remote_game(&self, resource: &DenialSurfaceFrameTimelineV1) -> Option<u64> {
        self.frame_timeline
            .game
            .as_ref()
            .filter(|game| game.remote.as_ref() == Some(resource))
            .map(|game| game.key)
    }

    /// `output` switches between `rates` (mHz, the user's first).
    pub(crate) fn set_output_refresh_rates(&mut self, output: OutputId, rates: Vec<u32>) {
        self.frame_timeline.set_refresh_rates(output, rates);
    }

    /// `output` now shows `millihertz`: its wl_output mode says so, and
    /// presentation feedback carries that period. `user` is the rate (mHz)
    /// the user chose, which stays listed.
    pub(crate) fn output_refresh_shown(&mut self, output: OutputId, millihertz: u32, user: u32) {
        let Some(entry) = self.outputs.iter().find(|entry| entry.id == output) else {
            return;
        };
        let Some(current) = entry.output.current_mode() else {
            return;
        };
        let Ok(refresh) = i32::try_from(millihertz) else {
            return;
        };
        if current.refresh == refresh {
            return;
        }
        let mode = smithay::output::Mode {
            size: current.size,
            refresh,
        };
        entry
            .output
            .change_current_state(Some(mode), None, None, None);
        // The preferred mode and the user's stay listed; a switched-to rate
        // goes when the output leaves it.
        if entry.output.preferred_mode() != Some(current)
            && u32::try_from(current.refresh).ok() != Some(user)
        {
            entry.output.delete_mode(current);
        }
    }

    pub(in crate::wayland_frontend) fn invalidate_frame_timeline(&mut self) {
        self.frame_timeline.reset();
    }

    pub(in crate::wayland_frontend) fn invalidate_output_frame_timeline(
        &mut self,
        output: OutputId,
    ) {
        self.frame_timeline.begin_new_epoch(output);
    }

    pub(super) fn frame_timeline_output_id(&self, resource: &WlOutput) -> Option<OutputId> {
        let output = Output::from_resource(resource)?;
        self.outputs
            .iter()
            .find(|entry| entry.output == output)
            .map(|entry| entry.id)
    }

    pub(super) fn register_surface_timeline(
        &mut self,
        surface: &WlSurface,
        resource: &DenialSurfaceFrameTimelineV1,
    ) -> Result<(), TargetError> {
        with_states(surface, |states| {
            states
                .data_map
                .insert_if_missing_threadsafe(|| Mutex::new(SurfaceTimelineState::default()));
            let state = states
                .data_map
                .get::<Mutex<SurfaceTimelineState>>()
                .expect("surface timeline state was just installed");
            let mut state = lock_surface_state(state);
            if state.owner.is_some() {
                return Err(TargetError::InvalidIdentity);
            }
            state.owner = Some(resource.id());
            state.pending = None;
            Ok(())
        })
    }

    pub(super) fn unregister_surface_timeline(
        &mut self,
        surface: &WlSurface,
        resource: &DenialSurfaceFrameTimelineV1,
    ) {
        with_states(surface, |states| {
            let Some(state) = states.data_map.get::<Mutex<SurfaceTimelineState>>() else {
                return;
            };
            let mut state = lock_surface_state(state);
            if state.owner.as_ref() == Some(&resource.id()) {
                state.owner = None;
                state.pending = None;
            }
        });
    }

    pub(super) fn set_surface_target(
        &mut self,
        surface_resource: &DenialSurfaceFrameTimelineV1,
        surface: &WlSurface,
        timeline: &DenialOutputFrameTimelineV1,
        token: FrameToken,
    ) {
        let subscription = self.frame_timeline.subscriptions.get(&timeline.id());
        let output = subscription.and_then(|subscription| subscription.output);
        let mut rejection = if token.epoch == 0
            || token.sequence == 0
            || output.and_then(|output| self.frame_timeline.current_epoch(output))
                != Some(token.epoch)
            || token.sequence > self.frame_timeline.next_sequence
        {
            Some(TargetRejection::InvalidIdentity)
        } else {
            None
        };
        if rejection.is_none() && subscription.is_none_or(|subscription| !subscription.active) {
            rejection = Some(TargetRejection::InactiveTimeline);
        }
        if rejection.is_none()
            && let (Some(grant), Some(subscription), Some(output)) =
                (self.frame_timeline.grants.get(&token), subscription, output)
            && (grant.output != output || !subscription.grants.contains(&token))
        {
            rejection = Some(TargetRejection::WrongOutput);
        }

        with_states(surface, |states| {
            let Some(state) = states.data_map.get::<Mutex<SurfaceTimelineState>>() else {
                warn!(
                    ?token,
                    "ignored target for a surface without timeline state"
                );
                return;
            };
            let mut state = lock_surface_state(state);
            if state.owner.as_ref() != Some(&surface_resource.id()) {
                warn!(
                    ?token,
                    "ignored target from a stale surface timeline object"
                );
                return;
            }
            if state
                .last_consumed
                .is_some_and(|previous| !newer(token, previous))
                || state.pending.as_ref().is_some_and(|pending| {
                    pending.rejection.is_none() && !newer(token, pending.token)
                })
            {
                rejection = Some(TargetRejection::Regression);
            }
            state.pending = Some(PendingSurfaceTarget {
                token,
                timeline: timeline.id(),
                output,
                rejection,
            });
        });
    }

    /// Consume the double-buffered target and decide whether this commit is
    /// latched for its grant. A commit that cannot be still applies, untargeted,
    /// once its buffer is ready: cancelling it would leave its state cached
    /// until the surface's next commit.
    pub(in crate::wayland_frontend) fn accept_frame_timeline_commit(
        &mut self,
        surface: &WlSurface,
        has_new_buffer: bool,
        on_plane: bool,
    ) -> Option<FrameTargetReservation> {
        let surface_id = surface.id();
        let state = with_states(surface, |states| {
            states
                .data_map
                .get::<Mutex<SurfaceTimelineState>>()
                .map(|state| {
                    let mut state = lock_surface_state(state);
                    if state.owner.is_none() {
                        return (false, None);
                    }
                    let pending = state.pending.take();
                    if let Some(pending) = pending.as_ref()
                        && pending.rejection.is_none()
                    {
                        state.last_consumed = Some(pending.token);
                    }
                    (true, pending)
                })
                .unwrap_or((false, None))
        });
        let (constrained, pending) = state;
        if !constrained {
            return None;
        }
        let Some(pending) = pending else {
            if has_new_buffer {
                warn!(
                    ?surface_id,
                    frame_state = "untargeted",
                    "applying an untargeted exact-timeline buffer commit"
                );
            }
            return None;
        };
        if let Some(rejection) = pending.rejection {
            debug!(
                ?surface_id,
                frame_epoch = pending.token.epoch,
                frame_sequence = pending.token.sequence,
                frame_state = rejection.name(),
                "applying a commit with a semantically invalid target untargeted"
            );
            return None;
        }
        if !has_new_buffer {
            self.frame_timeline.discarded_by_configure(pending.token);
            debug!(
                ?surface_id,
                frame_epoch = pending.token.epoch,
                frame_sequence = pending.token.sequence,
                frame_state = "discarded_by_configure",
                "surface target was consumed by a commit without a new buffer"
            );
            return None;
        }
        let manager = &mut self.frame_timeline;
        let direct_game = manager
            .game
            .as_mut()
            .filter(|game| on_plane && game.content.as_ref() == Some(&surface_id));
        let direct = direct_game.is_some();
        if let Some(game) = direct_game
            && game
                .direct_subscription
                .as_ref()
                .is_none_or(|(s, id)| s != surface || id != &pending.timeline)
        {
            game.direct_subscription = Some((surface.clone(), pending.timeline.clone()));
        }
        let eligible_grant = manager.reserve_commit(&pending, direct, Instant::now());
        debug!(
            ?surface_id,
            frame_epoch = pending.token.epoch,
            frame_sequence = pending.token.sequence,
            frame_state = if eligible_grant.is_some() {
                "accepted"
            } else {
                "missed_deadline"
            },
            "consumed exact surface target"
        );
        if eligible_grant.is_none() {
            manager.missed(pending.token);
        }
        eligible_grant
    }

    pub(in crate::wayland_frontend) fn frame_target_ready(
        &mut self,
        target: FrameTargetReservation,
        surface: ObjectId,
    ) {
        self.frame_timeline.ready(target.token);
        debug!(
            ?surface,
            frame_epoch = target.token.epoch,
            frame_sequence = target.token.sequence,
            frame_state = "ready",
            "targeted surface commit became ready before its latch"
        );
    }

    pub(in crate::wayland_frontend) fn frame_target_missed(
        &mut self,
        target: FrameTargetReservation,
        surface: ObjectId,
    ) {
        self.frame_timeline.missed(target.token);
        debug!(
            ?surface,
            frame_epoch = target.token.epoch,
            frame_sequence = target.token.sequence,
            frame_state = "missed_deadline",
            "targeted surface commit missed its latch"
        );
    }

    pub(in crate::wayland_frontend) fn frame_target_blocker(
        &self,
        target: FrameTargetReservation,
    ) -> FrameDeadlineBlocker {
        // Epochs start at one, so a detached zero guard reads as ended.
        let guard = self
            .frame_timeline
            .epochs
            .get(&target.output)
            .map(|current| Arc::clone(&current.guard))
            .unwrap_or_default();
        FrameDeadlineBlocker::new(target.deadline, guard, target.token.epoch)
    }

    pub(crate) fn direct_slot_deadline(&self) -> Option<Instant> {
        self.frame_timeline
            .open_direct
            .as_ref()
            .map(|slot| slot.until)
    }

    pub(crate) fn ready_direct_slot(&self) -> Option<(FrameTick, i64)> {
        let manager = &self.frame_timeline;
        let slot = manager.open_direct.as_ref()?;
        let grant = manager.grants.get(&slot.previous)?;
        let game = manager.game.as_ref()?;
        let (surface, id) = game.direct_subscription.as_ref()?;
        if grant.ready_commits == 0
            || game.content.as_ref() != Some(&surface.id())
            || id != &slot.subscription
            || !crate::client_release::latches_unsignaled(surface)
        {
            return None;
        }
        Some((slot.tick, self.surface_id(surface)? as i64))
    }

    pub(crate) fn close_direct_slot(&mut self, rendered: bool) -> std::io::Result<()> {
        if self
            .frame_timeline
            .close_direct_slot(rendered, Instant::now())
        {
            self.display_handle.flush_clients()?;
        }
        Ok(())
    }

    /// Grants the flip after `tick`'s. A commit that Denial composes latches
    /// at `tick`'s flip, where the next tick renders it. `direct_lead` is the
    /// output's submit lead while it shows a client's buffer on a direct
    /// plane: the game whose buffer that is gets `direct_latch` instead.
    pub(in crate::wayland_frontend) fn publish_frame_grant(
        &mut self,
        tick: FrameTick,
        direct_lead: Option<Duration>,
        unused: bool,
    ) -> usize {
        let latch = self.presentation.timeline_time(tick.presentation_target);
        let Some(target_instant) = tick.presentation_target.checked_add(tick.nominal_interval)
        else {
            return 0;
        };
        let target = self.presentation.timeline_time(target_instant);
        let direct = self.frame_timeline.game.as_ref().and_then(|game| {
            let (surface, subscription) = game.direct_subscription.as_ref()?;
            let lead = direct_lead?;
            (game.content.as_ref() == Some(&surface.id())
                && crate::client_release::latches_unsignaled(surface))
            .then(|| (subscription.clone(), lead))
        });
        self.frame_timeline
            .publish(tick, latch, target, direct, unused)
    }
}

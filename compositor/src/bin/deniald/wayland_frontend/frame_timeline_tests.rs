use super::*;
use smithay::reexports::wayland_server::Display;
use smithay::reexports::wayland_server::backend::ClientData;
use std::io::{ErrorKind, Read};
use std::os::unix::net::UnixStream;

const GRANT: u32 = 0;
const EPOCH: u32 = 1;
const PERIOD: Duration = Duration::from_micros(8_333);

struct TestClient;
impl ClientData for TestClient {}

/// One client connection with real timeline objects; no compositor
/// session, output or surface.
struct Fixture {
    display: Display<RuntimeState>,
    manager: FrameTimelineManager,
    client: Client,
    socket: UnixStream,
}

impl Fixture {
    fn new() -> Self {
        let display = Display::<RuntimeState>::new().unwrap();
        let mut handle = display.handle();
        let manager = FrameTimelineManager::new(&handle);
        let (socket, server) = UnixStream::pair().unwrap();
        socket.set_nonblocking(true).unwrap();
        let client = handle.insert_client(server, Arc::new(TestClient)).unwrap();
        Self {
            display,
            manager,
            client,
            socket,
        }
    }

    fn subscribe(&mut self, output: u64) -> ObjectId {
        let output = Some(OutputId(output));
        let resource = self
            .client
            .create_resource::<DenialOutputFrameTimelineV1, _, RuntimeState>(
                &self.display.handle(),
                1,
                OutputTimelineUserData { _output: output },
            )
            .unwrap();
        let id = resource.id();
        self.manager.register(output, resource);
        self.manager.set_active(&id, true);
        id
    }

    fn tick(&mut self, output: u64, sequence: u64, period: Duration) -> FrameToken {
        let now = Instant::now();
        let output = OutputId(output);
        self.manager.publish(
            FrameTick {
                output,
                sequence,
                nominal_interval: period,
                interval: period,
                render_deadline: now,
                presentation_target: now + period,
            },
            Duration::from_secs(1),
            Duration::from_secs(2),
            None,
            false,
        );
        self.manager
            .grants
            .iter()
            .filter(|(_, record)| record.output == output)
            .map(|(token, _)| *token)
            .max_by_key(|token| token.sequence)
            .unwrap()
    }

    fn guard(&self, output: u64) -> Arc<AtomicU64> {
        Arc::clone(&self.manager.epochs[&OutputId(output)].guard)
    }

    fn holds(&self, subscription: &ObjectId, token: FrameToken) -> bool {
        self.manager.subscriptions[subscription]
            .grants
            .contains(&token)
    }

    /// (object, opcode) of every event sent since the last call.
    fn events(&mut self) -> Vec<(u32, u32)> {
        self.packets()
            .into_iter()
            .map(|(id, op, _)| (id, op))
            .collect()
    }

    fn packets(&mut self) -> Vec<(u32, u32, Vec<u32>)> {
        read_packets(&mut self.display, &mut self.socket)
    }

    /// A subscription of another client, and that client's connection.
    fn subscribe_foreign(&mut self, output: u64) -> (ObjectId, UnixStream) {
        let (socket, server) = UnixStream::pair().unwrap();
        socket.set_nonblocking(true).unwrap();
        let client = self
            .display
            .handle()
            .insert_client(server, Arc::new(TestClient))
            .unwrap();
        let own = std::mem::replace(&mut self.client, client);
        let id = self.subscribe(output);
        self.client = own;
        (id, socket)
    }
}

/// (object, opcode, arguments) of every event `socket`'s client was sent
/// since the last call.
fn read_packets(
    display: &mut Display<RuntimeState>,
    socket: &mut UnixStream,
) -> Vec<(u32, u32, Vec<u32>)> {
    display.flush_clients().unwrap();
    let mut bytes = Vec::new();
    let mut buffer = [0; 4096];
    loop {
        match socket.read(&mut buffer) {
            Ok(0) => break,
            Ok(count) => bytes.extend_from_slice(&buffer[..count]),
            Err(error) if error.kind() == ErrorKind::WouldBlock => break,
            Err(error) => panic!("reading protocol events: {error}"),
        }
    }
    let words = bytes
        .chunks_exact(4)
        .map(|word| u32::from_ne_bytes(word.try_into().unwrap()))
        .collect::<Vec<_>>();
    let mut events = Vec::new();
    let mut offset = 0;
    while offset < words.len() {
        let length = (words[offset + 1] >> 16) as usize / 4;
        events.push((
            words[offset],
            words[offset + 1] & 0xffff,
            words[offset + 2..offset + length].to_vec(),
        ));
        offset += length;
    }
    events
}

const LEAD: Duration = Duration::from_millis(2);

/// Ticks one period apart from `base`, and their grants' regular times.
fn direct_tick(base: Instant, sequence: u32) -> FrameTick {
    FrameTick {
        output: OutputId(1),
        sequence: u64::from(sequence),
        render_deadline: base + PERIOD * sequence,
        presentation_target: base + PERIOD * (sequence + 1),
        nominal_interval: PERIOD,
        interval: PERIOD,
    }
}

fn publish_direct(
    fixture: &mut Fixture,
    base: Instant,
    sequence: u32,
    direct: Option<&ObjectId>,
    unused: bool,
) {
    fixture.manager.publish(
        direct_tick(base, sequence),
        PERIOD * (sequence + 1),
        PERIOD * (sequence + 2),
        direct.map(|id| (id.clone(), LEAD)),
        unused,
    );
}

/// latch_nsec and target_nsec of the grant `id` received (all in second
/// zero).
fn grant_times(packets: &[(u32, u32, Vec<u32>)], id: &ObjectId) -> (u32, u32) {
    let (_, _, words) = packets
        .iter()
        .find(|(object, op, _)| *object == id.protocol_id() && *op == GRANT)
        .expect("the subscription received a grant");
    (words[6], words[9])
}

#[test]
fn a_direct_buffer_latches_the_submit_lead_before_its_flip() {
    let mut fixture = Fixture::new();
    let game = fixture.subscribe(1);
    let clock = fixture.subscribe(1);
    let (foreign, mut foreign_socket) = fixture.subscribe_foreign(1);
    let base = Instant::now();
    publish_direct(&mut fixture, base, 1, Some(&game), false);

    let flip = (PERIOD * 3).subsec_nanos();
    let direct = (PERIOD * 3 - LEAD).subsec_nanos();
    let tick = (PERIOD * 2).subsec_nanos();
    let packets = fixture.packets();
    // The client whose buffer is on the plane is told that buffer's
    // latch on each of its timelines of the output.
    assert_eq!(grant_times(&packets, &game), (direct, flip));
    assert_eq!(grant_times(&packets, &clock), (direct, flip));
    // Another client's buffer is composed: it latches at the tick.
    let packets = read_packets(&mut fixture.display, &mut foreign_socket);
    assert_eq!(grant_times(&packets, &foreign), (tick, flip));

    let record = fixture.manager.grants.values().next().unwrap();
    assert_eq!(record.latch_deadline, base + PERIOD * 2);
    assert_eq!(
        record.direct,
        Some((game.clone(), base + PERIOD * 3 - LEAD))
    );
}

#[test]
fn only_the_direct_subscriber_can_fill_an_unused_slot_before_its_successor() {
    let mut fixture = Fixture::new();
    let game = fixture.subscribe(1);
    let clock = fixture.subscribe(1);
    let base = Instant::now();
    let output = OutputId(1);
    let tick = |sequence| direct_tick(base, sequence);
    let publish =
        |f: &mut Fixture, sequence, unused| publish_direct(f, base, sequence, Some(&game), unused);
    publish(&mut fixture, 1, false);
    publish(&mut fixture, 2, true);
    let slot = fixture.manager.open_direct.as_ref().unwrap();
    let previous = slot.previous;
    let successor = slot.successor.token;
    let cutoff = slot.until;
    // The slot's buffer flips at this tick's target.
    assert_eq!(cutoff, tick(2).presentation_target - LEAD);
    let pending = PendingSurfaceTarget {
        token: previous,
        timeline: game.clone(),
        output: Some(output),
        rejection: None,
    };
    let arrival = tick(2).render_deadline + PERIOD / 2;
    assert!(fixture.holds(&clock, successor));
    assert!(!fixture.holds(&game, successor));
    assert!(
        fixture
            .manager
            .reserve_commit(&pending, false, arrival)
            .is_none()
    );
    assert_eq!(
        fixture
            .manager
            .reserve_commit(&pending, true, arrival)
            .unwrap()
            .deadline,
        cutoff
    );
    assert!(
        fixture
            .manager
            .reserve_commit(&pending, true, cutoff)
            .is_none()
    );
    fixture.manager.ready(previous);
    assert!(fixture.manager.close_direct_slot(true, arrival));
    assert!(!fixture.manager.close_direct_slot(true, arrival));
    assert!(fixture.holds(&game, successor));
    assert!(
        fixture
            .manager
            .reserve_commit(&pending, true, arrival)
            .is_none()
    );
    fixture.manager.presented(output, tick(2).sequence);
    assert!(!fixture.manager.grants.contains_key(&previous));

    // No client arrival releases the successor at the cutoff as well.
    publish(&mut fixture, 3, true);
    let slot = fixture.manager.open_direct.as_ref().unwrap();
    let (next, cutoff) = (slot.successor.token, slot.until);
    fixture.packets();
    assert!(fixture.manager.close_direct_slot(false, cutoff));
    assert!(!fixture.holds(&game, successor));
    assert!(fixture.holds(&game, next));
    // It is handed out a period before its own latch.
    let (latch, target) = grant_times(&fixture.packets(), &game);
    assert_eq!(latch, (PERIOD * 5 - LEAD).subsec_nanos());
    assert_eq!(target, (PERIOD * 5).subsec_nanos());
    assert_eq!(
        fixture.manager.grants[&next].direct,
        Some((game.clone(), cutoff + PERIOD))
    );

    // A normal render already used this generation.
    publish(&mut fixture, 4, false);
    assert!(fixture.manager.open_direct.is_none());
    assert!(!fixture.holds(&game, next));
}

#[test]
fn a_grant_whose_latch_passed_is_not_handed_out() {
    let mut fixture = Fixture::new();
    let game = fixture.subscribe(1);
    let base = Instant::now();
    publish_direct(&mut fixture, base, 1, Some(&game), false);
    publish_direct(&mut fixture, base, 2, Some(&game), true);
    let slot = fixture.manager.open_direct.as_ref().unwrap();
    let (previous, successor) = (slot.previous, slot.successor.token);
    fixture.packets();

    // The slot is closed only after its successor's latch, as after a
    // stalled wake.
    let late = direct_tick(base, 3).presentation_target - LEAD;
    assert!(!fixture.manager.close_direct_slot(false, late));
    assert!(!fixture.manager.grants.contains_key(&previous));
    assert!(!fixture.holds(&game, successor));
    assert!(fixture.packets().is_empty());
}

#[test]
fn a_direct_grant_ends_at_its_tick_once_the_output_composes() {
    let mut fixture = Fixture::new();
    let game = fixture.subscribe(1);
    let base = Instant::now();
    let output = OutputId(1);
    publish_direct(&mut fixture, base, 1, Some(&game), false);
    let direct = *fixture.manager.grants.keys().next().unwrap();
    let pending = PendingSurfaceTarget {
        token: direct,
        timeline: game.clone(),
        output: Some(output),
        rejection: None,
    };
    // Before its tick the grant takes a commit as any other does.
    let early = direct_tick(base, 1).render_deadline + PERIOD / 2;
    assert!(
        fixture
            .manager
            .reserve_commit(&pending, true, early)
            .is_some()
    );
    fixture.packets();

    // The plane was refused: the tick renders nothing, yet no slot opens.
    publish_direct(&mut fixture, base, 2, None, true);
    assert!(fixture.manager.open_direct.is_none());
    assert!(!fixture.manager.grants.contains_key(&direct));
    // A commit after the tick misses the grant and applies untargeted,
    // for the next tick to compose.
    let late = direct_tick(base, 2).render_deadline + PERIOD / 2;
    assert!(
        fixture
            .manager
            .reserve_commit(&pending, true, late)
            .is_none()
    );
    // The next grant latches at the tick again, and is handed out at once.
    let (latch, target) = grant_times(&fixture.packets(), &game);
    assert_eq!(latch, (PERIOD * 3).subsec_nanos());
    assert_eq!(target, (PERIOD * 4).subsec_nanos());
}

#[test]
fn disarm_keeps_grants_other_subscriptions_hold() {
    let mut fixture = Fixture::new();
    let first = fixture.subscribe(1);
    let second = fixture.subscribe(1);
    let other_output = fixture.subscribe(2);
    let shared = fixture.tick(1, 10, PERIOD);
    let other = fixture.tick(2, 20, PERIOD);
    fixture.events();

    fixture.manager.set_active(&first, false);
    assert!(fixture.manager.grants.contains_key(&shared));
    assert!(fixture.holds(&second, shared));
    assert!(fixture.holds(&other_output, other));
    assert!(fixture.events().is_empty(), "no epoch ended");

    fixture.manager.set_active(&second, false);
    assert!(!fixture.manager.grants.contains_key(&shared));
    assert!(fixture.manager.grants.contains_key(&other));

    // Re-arming announces the unchanged epoch and replays nothing.
    fixture.manager.set_active(&first, true);
    assert_eq!(fixture.events(), [(first.protocol_id(), EPOCH)]);
    assert_eq!(
        fixture.manager.subscriptions[&first].announced_epoch,
        Some(shared.epoch)
    );
    assert!(fixture.manager.subscriptions[&first].grants.is_empty());
}

#[test]
fn retiming_one_output_keeps_other_outputs_grants() {
    let mut fixture = Fixture::new();
    let retimed = fixture.subscribe(1);
    let steady = fixture.subscribe(2);
    let aborted = fixture.tick(1, 10, PERIOD);
    let kept = fixture.tick(2, 20, PERIOD);
    let deadline = Instant::now() + Duration::from_secs(1);
    let aborted_blocker = FrameDeadlineBlocker::new(deadline, fixture.guard(1), aborted.epoch);
    let kept_blocker = FrameDeadlineBlocker::new(deadline, fixture.guard(2), kept.epoch);
    fixture.events();

    let next = fixture.tick(1, 11, Duration::from_micros(16_666));
    assert_ne!(next.epoch, aborted.epoch);
    assert!(!fixture.manager.grants.contains_key(&aborted));
    assert!(fixture.holds(&steady, kept));
    assert_eq!(aborted_blocker.state(), BlockerState::Released);
    assert_eq!(kept_blocker.state(), BlockerState::Pending);
    assert_eq!(
        fixture.events(),
        [
            (retimed.protocol_id(), EPOCH),
            (retimed.protocol_id(), GRANT)
        ]
    );

    // The older epoch on output 2 still orders after output 1's grant.
    let later = fixture.tick(2, 21, PERIOD);
    assert!(later.epoch < next.epoch);
    assert!(newer(later, next));
}

#[test]
fn disarm_keeps_a_latched_grant_until_presentation() {
    let mut fixture = Fixture::new();
    let subscription = fixture.subscribe(1);
    let latched = fixture.tick(1, 10, PERIOD);
    fixture.manager.ready(latched);
    let pending = fixture.tick(1, 11, PERIOD);

    fixture.manager.set_active(&subscription, false);
    assert!(fixture.manager.grants.contains_key(&latched));
    assert!(!fixture.manager.grants.contains_key(&pending));

    fixture.manager.presented(OutputId(1), 11);
    assert!(fixture.manager.grants.is_empty());
}

#[test]
fn output_reset_spares_other_outputs() {
    let mut fixture = Fixture::new();
    fixture.subscribe(1);
    let steady = fixture.subscribe(2);
    let aborted = fixture.tick(1, 10, PERIOD);
    let kept = fixture.tick(2, 20, PERIOD);
    fixture.events();

    fixture.manager.begin_new_epoch(OutputId(1));
    assert!(!fixture.manager.grants.contains_key(&aborted));
    assert!(fixture.holds(&steady, kept));

    fixture.manager.reset();
    assert!(fixture.manager.grants.is_empty());
    assert!(fixture.events().contains(&(steady.protocol_id(), EPOCH)));
}

#[test]
fn acquire_before_deadline_settles_target_once() {
    let now = Instant::now();
    let guard = Arc::new(AtomicU64::new(7));
    let blocker = FrameDeadlineBlocker::new(now + Duration::from_secs(1), guard, 7);

    assert_eq!(blocker.state(), BlockerState::Pending);
    assert_eq!(blocker.release_if_on_time(now), Some(true));
    assert_eq!(blocker.state(), BlockerState::Released);
    assert!(!blocker.miss_if_pending());
    assert_eq!(blocker.release_if_on_time(now), None);
}

#[test]
fn acquire_at_or_after_deadline_misses_target() {
    let now = Instant::now();
    for acquired_at in [now, now + Duration::from_nanos(1)] {
        let blocker = FrameDeadlineBlocker::new(now, Arc::new(AtomicU64::new(7)), 7);
        assert_eq!(blocker.release_if_on_time(acquired_at), Some(false));
        assert_eq!(blocker.state(), BlockerState::Released);
        assert!(!blocker.miss_if_pending());
    }
}

#[test]
fn deadline_wins_if_dispatched_before_acquire() {
    let now = Instant::now();
    let blocker =
        FrameDeadlineBlocker::new(now + Duration::from_secs(1), Arc::new(AtomicU64::new(7)), 7);

    assert!(blocker.miss_if_pending());
    assert_eq!(blocker.state(), BlockerState::Released);
    assert_eq!(blocker.release_if_on_time(now), None);
}

#[test]
fn invalidated_epoch_releases_without_readiness() {
    let now = Instant::now();
    let guard = Arc::new(AtomicU64::new(7));
    let blocker = FrameDeadlineBlocker::new(now + Duration::from_secs(1), Arc::clone(&guard), 7);
    guard.store(8, Ordering::Release);

    assert_eq!(blocker.state(), BlockerState::Released);
    assert_eq!(blocker.release_if_on_time(now), Some(false));
    assert!(!blocker.miss_if_pending());
}

#[test]
fn identity_conversion_preserves_all_bits() {
    let value = 0xfedc_ba98_7654_3210;
    let (high, low) = split_u64(value);
    assert_eq!(join_u64(high, low), value);
}

#[test]
fn phase_adjustment_does_not_advance_epoch() {
    let now = Instant::now();
    let nominal = Duration::from_micros(8_333);
    let previous = OutputCadence {
        sequence: 41,
        nominal_interval: nominal,
    };
    let phase_adjusted_tick = FrameTick {
        output: OutputId(7),
        sequence: 42,
        nominal_interval: nominal,
        interval: nominal + Duration::from_micros(100),
        render_deadline: now,
        presentation_target: now + nominal + Duration::from_micros(100),
    };

    assert!(!cadence_changed(previous, phase_adjusted_tick));
    assert!(cadence_changed(
        previous,
        FrameTick {
            nominal_interval: Duration::from_micros(16_666),
            ..phase_adjusted_tick
        }
    ));
}

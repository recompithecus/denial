//! Libinput source adapter with an explicit end-of-batch edge.
//!
//! Smithay drains every queued libinput event in one `EventSource` callback,
//! but calloop normally exposes only the individual events to the compositor.
//! The final edge lets Denial flush Wayland clients once after the whole batch
//! without adding a timer, wakeup fd, or allocation to the input path.
//!
//! `udev_assign_seat` and `resume` queue a device-added event for every
//! device of the seat, and `suspend` a device-removed event, with nothing to
//! read on libinput's descriptor. Smithay drains the queue only when that
//! descriptor is readable, so after a restart no device existed until some
//! unrelated input or udev event arrived. Before the loop sleeps, the source
//! looks at the head of libinput's queue (a peek that reads nothing) and,
//! while it holds a device event, takes a turn of its own to hand those over
//! as Smithay would. Every other event stays Smithay's.

use std::io;
use std::{
    cell::RefCell,
    collections::HashSet,
    ffi::OsStr,
    os::fd::{AsFd, AsRawFd, BorrowedFd, OwnedFd},
    path::{Path, PathBuf},
    rc::Rc,
};

use smithay::backend::input::{
    Event as InputEventTrait, InputEvent, InputTime, PointerMotionEvent, TouchEvent,
};
use smithay::backend::libinput::LibinputInputBackend;
use smithay::backend::session::Session;
use smithay::backend::session::libseat::LibSeatSession;
use smithay::reexports::calloop::{
    self, EventSource, Poll, PostAction, Readiness, Token, TokenFactory,
};
use smithay::reexports::calloop::{Interest, LoopHandle, Mode, generic::Generic};
use smithay::reexports::input::{
    self as libinput, AsRaw as _, Libinput, event::DeviceEvent, event::EventTrait as _,
};
use smithay::reexports::rustix::{fs::OFlags, io as rustix_io, ioctl};
use smithay::reexports::udev;
use smithay::utils::{Logical, Point};
use tracing::{debug, warn};

use super::super::RuntimeState;

#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct CoalescedPointerMotion {
    pub(super) delta: Point<f64, Logical>,
    pub(super) delta_unaccel: Point<f64, Logical>,
    pub(super) time: InputTime,
}

pub(super) enum InputBatchEvent {
    Input(InputEvent<LibinputInputBackend>),
    PointerMotion(CoalescedPointerMotion),
    Complete,
}

#[derive(Default)]
pub(super) struct InputBatchMetadata {
    pub(super) flush_clients: bool,
}

enum BatchCoalesced<T> {
    Pointer(CoalescedPointerMotion),
    Input(T),
}

struct MotionBatchCoalescer<D, T> {
    pending_pointer: Option<(D, CoalescedPointerMotion)>,
    pending_touch: Vec<(D, i32, T)>,
}

impl<D, T> Default for MotionBatchCoalescer<D, T> {
    fn default() -> Self {
        Self {
            pending_pointer: None,
            pending_touch: Vec::new(),
        }
    }
}

impl<D: PartialEq, T> MotionBatchCoalescer<D, T> {
    fn push_pointer(
        &mut self,
        device: D,
        motion: CoalescedPointerMotion,
        emit: &mut impl FnMut(BatchCoalesced<T>),
    ) {
        self.flush_touch(emit);
        match self.pending_pointer.as_mut() {
            Some((pending_device, pending_motion)) if *pending_device == device => {
                pending_motion.delta.x += motion.delta.x;
                pending_motion.delta.y += motion.delta.y;
                pending_motion.delta_unaccel.x += motion.delta_unaccel.x;
                pending_motion.delta_unaccel.y += motion.delta_unaccel.y;
                pending_motion.time = motion.time;
            }
            _ => {
                if let Some((_, previous)) = self.pending_pointer.replace((device, motion)) {
                    emit(BatchCoalesced::Pointer(previous));
                }
            }
        }
    }

    fn push_touch(
        &mut self,
        device: D,
        slot: i32,
        event: T,
        emit: &mut impl FnMut(BatchCoalesced<T>),
    ) {
        self.flush_pointer(emit);
        if let Some((_, _, existing)) = self
            .pending_touch
            .iter_mut()
            .find(|(existing_device, existing_slot, _)| {
                *existing_device == device && *existing_slot == slot
            })
        {
            *existing = event;
        } else {
            self.pending_touch.push((device, slot, event));
        }
    }

    fn flush_pointer(&mut self, emit: &mut impl FnMut(BatchCoalesced<T>)) {
        if let Some((_, motion)) = self.pending_pointer.take() {
            emit(BatchCoalesced::Pointer(motion));
        }
    }

    fn flush_touch(&mut self, emit: &mut impl FnMut(BatchCoalesced<T>)) {
        for (_, _, event) in self.pending_touch.drain(..) {
            emit(BatchCoalesced::Input(event));
        }
    }

    fn flush(&mut self, emit: &mut impl FnMut(BatchCoalesced<T>)) {
        self.flush_pointer(emit);
        self.flush_touch(emit);
    }
}

pub(super) struct LibinputBatchSource {
    inner: LibinputInputBackend,
    context: Libinput,
    /// The turn for device events queued with nothing to read.
    backlog: Option<Token>,
    coalescer: MotionBatchCoalescer<libinput::Device, InputEvent<LibinputInputBackend>>,
}

impl LibinputBatchSource {
    pub(super) fn new(context: Libinput) -> Self {
        Self {
            inner: LibinputInputBackend::new(context.clone()),
            context,
            backlog: None,
            coalescer: MotionBatchCoalescer::default(),
        }
    }

    fn device_event_queued(&self) -> bool {
        // SAFETY: the context lives as long as `self`; the call only reads the
        // type of the queue's head and leaves the queue as it is.
        let head = unsafe { libinput::ffi::libinput_next_event_type(self.context.as_raw_mut()) };
        head == libinput::ffi::libinput_event_type_LIBINPUT_EVENT_DEVICE_ADDED
            || head == libinput::ffi::libinput_event_type_LIBINPUT_EVENT_DEVICE_REMOVED
    }

    /// The queued device events, in order, as Smithay's backend reports them.
    fn drain_device_backlog(&mut self, mut deliver: impl FnMut(InputEvent<LibinputInputBackend>)) {
        while self.device_event_queued() {
            let Some(libinput::Event::Device(event)) = self.context.next() else {
                continue;
            };
            match event {
                DeviceEvent::Added(added) => deliver(InputEvent::DeviceAdded {
                    device: added.device(),
                }),
                DeviceEvent::Removed(removed) => deliver(InputEvent::DeviceRemoved {
                    device: removed.device(),
                }),
                _ => {}
            }
        }
    }
}

impl EventSource for LibinputBatchSource {
    type Event = InputBatchEvent;
    type Metadata = InputBatchMetadata;
    type Ret = ();
    type Error = io::Error;

    fn process_events<F>(
        &mut self,
        readiness: Readiness,
        token: Token,
        mut callback: F,
    ) -> Result<PostAction, Self::Error>
    where
        F: FnMut(Self::Event, &mut Self::Metadata) -> Self::Ret,
    {
        let mut dispatched = false;
        let mut metadata = InputBatchMetadata::default();
        let action = if Some(token) == self.backlog {
            self.drain_device_backlog(|event| {
                dispatched = true;
                callback(InputBatchEvent::Input(event), &mut metadata);
            });
            PostAction::Continue
        } else {
            let coalescer = &mut self.coalescer;
            let mut deliver = |coalesced: BatchCoalesced<InputEvent<LibinputInputBackend>>| match coalesced {
                BatchCoalesced::Pointer(motion) => {
                    callback(InputBatchEvent::PointerMotion(motion), &mut metadata);
                }
                BatchCoalesced::Input(event) => {
                    callback(InputBatchEvent::Input(event), &mut metadata);
                }
            };
            let action = self.inner.process_events(readiness, token, |event, _| {
                dispatched = true;
                match event {
                    InputEvent::PointerMotion { event } => {
                        let device = InputEventTrait::device(&event);
                        let motion = CoalescedPointerMotion {
                            delta: event.delta(),
                            delta_unaccel: event.delta_unaccel(),
                            time: InputEventTrait::time(&event),
                        };
                        coalescer.push_pointer(device, motion, &mut deliver);
                    }
                    InputEvent::TouchMotion { event } => {
                        let device = InputEventTrait::device(&event);
                        let slot = i32::from(event.slot());
                        coalescer.push_touch(
                            device,
                            slot,
                            InputEvent::TouchMotion { event },
                            &mut deliver,
                        );
                    }
                    other => {
                        coalescer.flush(&mut deliver);
                        deliver(BatchCoalesced::Input(other));
                    }
                }
            })?;
            coalescer.flush(&mut deliver);
            action
        };
        if dispatched {
            callback(InputBatchEvent::Complete, &mut metadata);
        }
        Ok(action)
    }

    fn register(
        &mut self,
        poll: &mut Poll,
        token_factory: &mut TokenFactory,
    ) -> calloop::Result<()> {
        self.backlog = Some(token_factory.token());
        self.inner.register(poll, token_factory)
    }

    fn reregister(
        &mut self,
        poll: &mut Poll,
        token_factory: &mut TokenFactory,
    ) -> calloop::Result<()> {
        self.backlog = Some(token_factory.token());
        self.inner.reregister(poll, token_factory)
    }

    fn unregister(&mut self, poll: &mut Poll) -> calloop::Result<()> {
        self.backlog = None;
        self.inner.unregister(poll)
    }

    const NEEDS_EXTRA_LIFECYCLE_EVENTS: bool = true;

    fn before_sleep(&mut self) -> calloop::Result<Option<(Readiness, Token)>> {
        Ok(self
            .backlog
            .filter(|_| self.device_event_queued())
            .map(|token| (Readiness::EMPTY, token)))
    }
}

const INPUT_EVENT_BYTES: usize = std::mem::size_of::<libc::input_event>();
const EV_KEY: u16 = 0x01;
const EV_ABS: u16 = 0x03;
/// The home (guide) button, the one a `home` `power.gamepadWakesDisplay`
/// lets light a dark screen.
const BTN_MODE: u16 = 0x13c;
const ABS_CNT: usize = 0x40;
/// Of joydev's ±32767 axis scale; `JoystickAxis::new` scales it to evdev's
/// per-axis range.
const JOYSTICK_AXIS_ACTIVITY_THRESHOLD: u64 = 512;
const JOYDEV_AXIS_SPAN: u64 = 65534;
/// udev types that make libinput keep a device; a joystick with none of them
/// is left to Denial.
const LIBINPUT_DEVICE_TYPES: [&str; 10] = [
    "ID_INPUT_KEY",
    "ID_INPUT_KEYBOARD",
    "ID_INPUT_MOUSE",
    "ID_INPUT_POINTINGSTICK",
    "ID_INPUT_SWITCH",
    "ID_INPUT_TABLET",
    "ID_INPUT_TABLET_PAD",
    "ID_INPUT_TOUCHPAD",
    "ID_INPUT_TOUCHSCREEN",
    "ID_INPUT_TRACKBALL",
];

/// libinput deliberately excludes gamepads. Keep a read-only watch on their
/// evdev nodes so gamepad buttons and meaningful axis motion participate in
/// the same compositor-owned idle clock. The seat session opens the nodes:
/// logind and seatd hand out evdev nodes and refuse joydev (`js*`) nodes.
/// `input_hotplug` runs the returned scan.
pub(super) fn joystick_scan(
    handle: &LoopHandle<'static, RuntimeState>,
    session: LibSeatSession,
) -> Box<dyn FnMut()> {
    let watched = Rc::new(RefCell::new(HashSet::new()));
    let handle = handle.clone();
    Box::new(move || scan_joysticks(&handle, &session, &watched))
}

fn scan_joysticks(
    handle: &LoopHandle<'static, RuntimeState>,
    session: &LibSeatSession,
    watched: &Rc<RefCell<HashSet<PathBuf>>>,
) {
    let paths = match joystick_nodes() {
        Ok(paths) => paths,
        Err(error) => {
            debug!(%error, "could not list joysticks for idle activity");
            return;
        }
    };
    for path in paths {
        if watched.borrow().contains(&path) {
            continue;
        }
        if let Err(error) = watch_joystick(handle, session.clone(), watched.clone(), path.clone()) {
            debug!(%error, device = %path.display(), "could not watch joystick for idle activity");
        }
    }
}

/// The evdev nodes of the joysticks libinput leaves alone, as udev has
/// classified them. A device udev has not finished with yet comes with its
/// udev event, which `input_hotplug` turns into a rescan.
fn joystick_nodes() -> io::Result<Vec<PathBuf>> {
    let mut enumerator = udev::Enumerator::new()?;
    enumerator.match_subsystem("input")?;
    enumerator.match_sysname("event*")?;
    enumerator.match_property("ID_INPUT_JOYSTICK", "1")?;
    enumerator.match_is_initialized()?;
    Ok(enumerator
        .scan_devices()?
        .filter(|device| {
            libinput_leaves_joystick(|name| {
                device
                    .property_value(name)
                    .is_some_and(|value| value == OsStr::new("1"))
            })
        })
        .filter_map(|device| device.devnode().map(Path::to_path_buf))
        .collect())
}

/// A joystick that udev also types as a keyboard, pointer, touch, tablet or
/// switch may be libinput's. The seat hands a node to one taker, so Denial
/// leaves those alone rather than race libinput for them.
fn libinput_leaves_joystick(has_type: impl Fn(&str) -> bool) -> bool {
    !LIBINPUT_DEVICE_TYPES.into_iter().any(has_type)
}

fn watch_joystick(
    handle: &LoopHandle<'static, RuntimeState>,
    mut session: LibSeatSession,
    watched: Rc<RefCell<HashSet<PathBuf>>>,
    path: PathBuf,
) -> Result<(), Box<dyn std::error::Error>> {
    let fd = session.open(
        Path::new(&path),
        OFlags::RDONLY | OFlags::CLOEXEC | OFlags::NONBLOCK,
    )?;
    watched.borrow_mut().insert(path.clone());
    let axes = joystick_axes(fd.as_fd());
    let device = SeatJoystickFd {
        fd: Some(fd),
        session,
        path,
        watched,
        axes: RefCell::new(axes),
    };
    handle.insert_source(
        Generic::new(device, Interest::READ, Mode::Level),
        |_, device, state| {
            let mut buffer = [0u8; INPUT_EVENT_BYTES * 64];
            let mut activity = false;
            let mut home = false;
            loop {
                match rustix_io::read(device.as_fd(), &mut buffer) {
                    Ok(0) => return Ok(PostAction::Remove),
                    Ok(read) => {
                        activity |= joystick_events_have_activity(
                            &buffer[..read],
                            &mut device.as_ref().axes.borrow_mut(),
                        );
                        home |= joystick_events_press_home(&buffer[..read]);
                    }
                    Err(rustix_io::Errno::AGAIN) => break,
                    // Unplugged, or revoked by a session pause; the session's
                    // return rescans.
                    Err(rustix_io::Errno::NODEV) => return Ok(PostAction::Remove),
                    Err(error) => {
                        warn!(%error, "joystick idle-activity source stopped");
                        return Ok(PostAction::Remove);
                    }
                }
            }
            // Gamepad input keeps a lit screen lit; only what
            // `power.gamepadWakesDisplay` allows lights a dark one.
            if activity {
                if state.frontend().settings.gamepad_wakes_display().wakes(home) {
                    state.note_user_activity();
                } else {
                    state.note_user_activity_keeping_dark();
                }
            }
            Ok(PostAction::Continue)
        },
    )?;
    Ok(())
}

/// Each absolute axis's range and current position, read without taking the
/// device: a node another program grabbed (EVIOCGRAB) answers too.
fn joystick_axes(fd: BorrowedFd<'_>) -> JoystickAxes {
    let mut axes = JoystickAxes::default();
    for (code, axis) in (0u8..).zip(axes.0.iter_mut()) {
        let mut info = libc::input_absinfo {
            value: 0,
            minimum: 0,
            maximum: 0,
            fuzz: 0,
            flat: 0,
            resolution: 0,
        };
        // Linux input.h: EVIOCGABS(abs) is _IOR('E', 0x40 + abs, struct input_absinfo).
        let request = ioctl::opcode::read::<libc::input_absinfo>(b'E', 0x40 + code);
        // SAFETY: the kernel writes one input_absinfo, the exact C-layout UAPI
        // structure, and the borrowed descriptor stays valid for the call.
        if unsafe { libc::ioctl(fd.as_raw_fd(), request as _, &mut info) } == 0 {
            *axis = JoystickAxis::new(info.minimum, info.maximum, info.value);
        }
    }
    axes
}

struct SeatJoystickFd {
    fd: Option<OwnedFd>,
    session: LibSeatSession,
    path: PathBuf,
    watched: Rc<RefCell<HashSet<PathBuf>>>,
    axes: RefCell<JoystickAxes>,
}

impl AsFd for SeatJoystickFd {
    fn as_fd(&self) -> BorrowedFd<'_> {
        self.fd
            .as_ref()
            .expect("joystick fd is unavailable before drop")
            .as_fd()
    }
}

impl Drop for SeatJoystickFd {
    fn drop(&mut self) {
        self.watched.borrow_mut().remove(&self.path);
        if let Some(fd) = self.fd.take()
            && let Err(error) = self.session.close(fd)
        {
            debug!(%error, device = %self.path.display(), "could not close joystick seat device");
        }
    }
}

/// One absolute axis: the position that last counted as activity, and the
/// distance from it that counts again.
#[derive(Clone, Copy, Debug, PartialEq)]
struct JoystickAxis {
    value: i32,
    threshold: u32,
}

impl JoystickAxis {
    /// joydev scales every axis to ±32767, where 512 counted as activity;
    /// evdev reports each axis in its own range, so take the same share of it.
    /// Any change counts on an axis of one or two steps, such as a hat.
    fn new(minimum: i32, maximum: i32, value: i32) -> Self {
        let span = u64::from(maximum.abs_diff(minimum));
        let threshold =
            (span * JOYSTICK_AXIS_ACTIVITY_THRESHOLD + JOYDEV_AXIS_SPAN / 2) / JOYDEV_AXIS_SPAN;
        Self {
            value,
            threshold: u32::try_from(threshold).unwrap_or(u32::MAX).max(1),
        }
    }
}

impl Default for JoystickAxis {
    fn default() -> Self {
        Self::new(0, 0, 0)
    }
}

struct JoystickAxes([JoystickAxis; ABS_CNT]);

impl Default for JoystickAxes {
    fn default() -> Self {
        Self([JoystickAxis::default(); ABS_CNT])
    }
}

/// Any button edge counts; an axis counts once it moves past its threshold
/// from the position that last counted. Other events (sync, misc) never count.
fn joystick_events_have_activity(bytes: &[u8], axes: &mut JoystickAxes) -> bool {
    let mut activity = false;
    for (kind, code, value) in input_events(bytes) {
        match kind {
            EV_KEY => activity = true,
            EV_ABS => {
                if let Some(axis) = axes.0.get_mut(usize::from(code))
                    && value.abs_diff(axis.value) >= axis.threshold
                {
                    axis.value = value;
                    activity = true;
                }
            }
            _ => {}
        }
    }
    activity
}

/// Whether the events press the home button. Its release and repeats do
/// not count: a press already lit the screen.
fn joystick_events_press_home(bytes: &[u8]) -> bool {
    input_events(bytes).any(|event| event == (EV_KEY, BTN_MODE, 1))
}

/// Each whole `struct input_event` as its type, code and value. It ends
/// with __u16 type, __u16 code, __s32 value, after a timestamp whose size
/// depends on the architecture.
fn input_events(bytes: &[u8]) -> impl Iterator<Item = (u16, u16, i32)> {
    bytes.as_chunks::<INPUT_EVENT_BYTES>().0.iter().map(|event| {
        let tail = &event[INPUT_EVENT_BYTES - 8..];
        (
            u16::from_ne_bytes([tail[0], tail[1]]),
            u16::from_ne_bytes([tail[2], tail[3]]),
            i32::from_ne_bytes([tail[4], tail[5], tail[6], tail[7]]),
        )
    })
}

#[cfg(test)]
mod joystick_activity_tests {
    use super::*;

    const EV_SYN: u16 = 0x00;
    const BTN_SOUTH: u16 = 0x130;
    const ABS_X: u16 = 0x00;
    const ABS_RZ: u16 = 0x05;
    const ABS_HAT0X: u16 = 0x10;

    fn event(kind: u16, code: u16, value: i32) -> [u8; INPUT_EVENT_BYTES] {
        let mut bytes = [0; INPUT_EVENT_BYTES];
        let tail = &mut bytes[INPUT_EVENT_BYTES - 8..];
        tail[..2].copy_from_slice(&kind.to_ne_bytes());
        tail[2..4].copy_from_slice(&code.to_ne_bytes());
        tail[4..].copy_from_slice(&value.to_ne_bytes());
        bytes
    }

    fn events(list: &[(u16, u16, i32)]) -> Vec<u8> {
        list.iter()
            .flat_map(|&(kind, code, value)| event(kind, code, value))
            .collect()
    }

    /// A pad with a centred 16-bit stick, an 8-bit trigger and a hat.
    fn pad_axes() -> JoystickAxes {
        let mut axes = JoystickAxes::default();
        axes.0[usize::from(ABS_X)] = JoystickAxis::new(-32768, 32767, 0);
        axes.0[usize::from(ABS_RZ)] = JoystickAxis::new(0, 255, 0);
        axes.0[usize::from(ABS_HAT0X)] = JoystickAxis::new(-1, 1, 0);
        axes
    }

    #[test]
    fn button_press_and_release_count_as_activity() {
        let mut axes = pad_axes();

        assert!(joystick_events_have_activity(
            &events(&[(EV_KEY, BTN_SOUTH, 1), (EV_SYN, 0, 0)]),
            &mut axes
        ));
        assert!(joystick_events_have_activity(
            &events(&[(EV_KEY, BTN_SOUTH, 0), (EV_SYN, 0, 0)]),
            &mut axes
        ));
    }

    #[test]
    fn only_a_home_button_press_presses_home() {
        let mut axes = pad_axes();
        let home = events(&[(EV_KEY, BTN_SOUTH, 1), (EV_KEY, BTN_MODE, 1), (EV_SYN, 0, 0)]);

        assert!(joystick_events_have_activity(&home, &mut axes));
        assert!(joystick_events_press_home(&home));
        // Its release or repeat, and other buttons, may not wake.
        assert!(!joystick_events_press_home(&events(&[
            (EV_KEY, BTN_MODE, 0),
            (EV_KEY, BTN_MODE, 2),
            (EV_KEY, BTN_SOUTH, 1),
            (EV_SYN, 0, 0)
        ])));
    }

    #[test]
    fn sync_and_misc_events_alone_are_not_activity() {
        let mut axes = pad_axes();

        assert!(!joystick_events_have_activity(
            &events(&[(EV_SYN, 0, 0), (0x04, 0x04, 0x90001), (EV_SYN, 0, 0)]),
            &mut axes
        ));
        assert!(!joystick_events_have_activity(&[], &mut axes));
    }

    #[test]
    fn stick_noise_below_joydev_equivalent_threshold_is_not_activity() {
        let mut axes = pad_axes();

        assert_eq!(axes.0[usize::from(ABS_X)].threshold, 512);
        assert!(!joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_X, 300), (EV_ABS, ABS_X, -511), (EV_SYN, 0, 0)]),
            &mut axes
        ));
        assert!(joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_X, 512), (EV_SYN, 0, 0)]),
            &mut axes
        ));
    }

    #[test]
    fn axis_threshold_is_measured_from_the_position_that_last_counted() {
        let mut axes = pad_axes();

        assert!(joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_X, 20_000)]),
            &mut axes
        ));
        // A stick resting off centre jitters around its new position.
        assert!(!joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_X, 20_300), (EV_ABS, ABS_X, 19_700)]),
            &mut axes
        ));
        assert!(joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_X, 0)]),
            &mut axes
        ));
    }

    #[test]
    fn axis_threshold_scales_with_the_axis_range() {
        let mut axes = pad_axes();

        assert_eq!(axes.0[usize::from(ABS_RZ)].threshold, 2);
        assert!(!joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_RZ, 1)]),
            &mut axes
        ));
        assert!(joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_RZ, 2)]),
            &mut axes
        ));
        assert!(joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_HAT0X, -1)]),
            &mut axes
        ));
    }

    #[test]
    fn initial_axis_position_is_the_baseline() {
        let mut axes = JoystickAxes::default();
        axes.0[usize::from(ABS_RZ)] = JoystickAxis::new(-32768, 32767, -32768);

        assert!(!joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_RZ, -32768)]),
            &mut axes
        ));
        assert!(joystick_events_have_activity(
            &events(&[(EV_ABS, ABS_RZ, 0)]),
            &mut axes
        ));
    }

    #[test]
    fn a_partial_trailing_event_is_ignored() {
        let mut axes = pad_axes();
        let press = event(EV_KEY, BTN_SOUTH, 1);

        assert!(!joystick_events_have_activity(
            &press[..INPUT_EVENT_BYTES - 1],
            &mut axes
        ));
    }

    #[test]
    fn libinput_leaves_joysticks_without_a_type_it_keeps() {
        let has = |types: &'static [&'static str]| move |name: &str| types.contains(&name);

        assert!(libinput_leaves_joystick(has(&["ID_INPUT_JOYSTICK"])));
        assert!(libinput_leaves_joystick(has(&[
            "ID_INPUT_JOYSTICK",
            "ID_INPUT_ACCELEROMETER"
        ])));
        assert!(!libinput_leaves_joystick(has(&[
            "ID_INPUT_JOYSTICK",
            "ID_INPUT_KEY"
        ])));
        assert!(!libinput_leaves_joystick(has(&[
            "ID_INPUT_JOYSTICK",
            "ID_INPUT_TABLET"
        ])));
    }
}

#[cfg(test)]
mod batch_coalescer_tests {
    use super::*;

    fn motion(dx: f64, dy: f64, ux: f64, uy: f64, micros: u64) -> CoalescedPointerMotion {
        CoalescedPointerMotion {
            delta: Point::from((dx, dy)),
            delta_unaccel: Point::from((ux, uy)),
            time: InputTime::from_micros(micros),
        }
    }

    #[derive(Debug, PartialEq)]
    enum Emitted {
        Pointer(CoalescedPointerMotion),
        Touch(&'static str),
        Marker(&'static str),
    }

    #[test]
    fn adjacent_same_device_pointer_motion_coalesces_deltas_and_latest_time() {
        let mut coalescer = MotionBatchCoalescer::<u32, &'static str>::default();
        let mut out = Vec::new();
        let mut emit = |ev| match ev {
            BatchCoalesced::Pointer(m) => out.push(Emitted::Pointer(m)),
            BatchCoalesced::Input(t) => out.push(Emitted::Touch(t)),
        };

        coalescer.push_pointer(1, motion(1.5, -2.0, 2.0, -3.0, 100), &mut emit);
        coalescer.push_pointer(1, motion(2.5, 5.0, 3.0, 7.0, 250), &mut emit);
        coalescer.push_pointer(2, motion(-1.0, 4.0, -1.0, 4.0, 300), &mut emit);
        coalescer.flush(&mut emit);

        assert_eq!(
            out,
            vec![
                Emitted::Pointer(motion(4.0, 3.0, 5.0, 4.0, 250)),
                Emitted::Pointer(motion(-1.0, 4.0, -1.0, 4.0, 300)),
            ]
        );
    }

    #[test]
    fn non_motion_events_flush_pointer_and_touch_without_reordering() {
        let mut coalescer = MotionBatchCoalescer::<u32, &'static str>::default();
        let mut out = Vec::new();
        fn emit(out: &mut Vec<Emitted>, ev: BatchCoalesced<&'static str>) {
            match ev {
                BatchCoalesced::Pointer(m) => out.push(Emitted::Pointer(m)),
                BatchCoalesced::Input(t) => out.push(Emitted::Touch(t)),
            }
        }

        coalescer.push_pointer(1, motion(3.0, 1.0, 3.0, 1.0, 10), &mut |ev| {
            emit(&mut out, ev)
        });
        coalescer.flush(&mut |ev| emit(&mut out, ev));
        out.push(Emitted::Marker("button_down"));
        coalescer.push_pointer(1, motion(2.0, 4.0, 2.0, 4.0, 20), &mut |ev| {
            emit(&mut out, ev)
        });
        coalescer.push_touch(9, 0, "s0_a", &mut |ev| emit(&mut out, ev));
        coalescer.push_touch(9, 1, "s1_a", &mut |ev| emit(&mut out, ev));
        coalescer.push_touch(9, 0, "s0_b", &mut |ev| emit(&mut out, ev));
        coalescer.flush(&mut |ev| emit(&mut out, ev));
        out.push(Emitted::Marker("touch_frame"));
        coalescer.push_touch(9, 0, "s0_c", &mut |ev| emit(&mut out, ev));
        coalescer.flush(&mut |ev| emit(&mut out, ev));

        assert_eq!(
            out,
            vec![
                Emitted::Pointer(motion(3.0, 1.0, 3.0, 1.0, 10)),
                Emitted::Marker("button_down"),
                Emitted::Pointer(motion(2.0, 4.0, 2.0, 4.0, 20)),
                Emitted::Touch("s0_b"),
                Emitted::Touch("s1_a"),
                Emitted::Marker("touch_frame"),
                Emitted::Touch("s0_c"),
            ]
        );
    }
}

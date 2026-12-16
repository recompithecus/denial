//! Finds the evdev nodes libinput leaves to Denial (joysticks) when udev
//! reports an input device or the seat session returns, instead of polling
//! `/dev/input`.

use std::cell::RefCell;
use std::error::Error;

use smithay::backend::session::libseat::LibSeatSession;
use smithay::reexports::calloop::{
    EventLoop, Interest, Mode, PostAction,
    generic::Generic,
    ping::{Ping, make_ping},
};
use smithay::reexports::udev;
use tracing::warn;

use super::super::RuntimeState;

/// Requests one coalesced rescan, for example after the session returns: a
/// paused session revokes the descriptors the scans opened.
pub(super) struct InputRescan(Ping);

impl InputRescan {
    pub(super) fn request(&self) {
        self.0.ping();
    }
}

pub(super) fn init(
    event_loop: &mut EventLoop<'static, RuntimeState>,
    session: &LibSeatSession,
) -> Result<InputRescan, Box<dyn Error>> {
    let handle = event_loop.handle();
    let scans = RefCell::new(vec![super::input_source::joystick_scan(
        &handle,
        session.clone(),
    )]);
    let run = move || {
        for scan in scans.borrow_mut().iter_mut() {
            scan();
        }
    };
    run();

    let (ping, source) = make_ping()?;
    handle.insert_source(source, move |_, _, _| run())?;
    let rescan = InputRescan(ping.clone());

    // udev announces a device once its rules have run: the properties that
    // pick out a joystick are in its database then. A node's own creation
    // comes before that, so watching `/dev/input` would miss them.
    let monitor = match udev::MonitorBuilder::new()
        .and_then(|builder| builder.match_subsystem("input"))
        .and_then(|builder| builder.listen())
    {
        Ok(monitor) => monitor,
        Err(error) => {
            warn!(%error, "cannot follow udev input events; input devices added later stay unwatched");
            return Ok(rescan);
        }
    };
    handle.insert_source(
        Generic::new(monitor, Interest::READ, Mode::Level),
        move |_, monitor, _| {
            if monitor.iter().count() > 0 {
                ping.ping();
            }
            Ok(PostAction::Continue)
        },
    )?;
    Ok(rescan)
}

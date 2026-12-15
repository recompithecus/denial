//! Virtual pointers (wlr-virtual-pointer-unstable-v1).
//!
//! `zwlr_virtual_pointer_manager_v1` lets a client of the session, such as
//! wlrctl, wayvnc or a desktop automation tool, add a pointer device and
//! move, click and scroll with it, as sway, labwc and Hyprland allow. Smithay
//! turns each request into an input event; this module sends those events
//! down the same routes as physical input, so focus, grabs, shortcuts and
//! the shell treat them alike.
//!
//! Relative motion is in logical pixels. Absolute motion maps the client's
//! extent onto the output it named when it made the pointer, or else onto
//! the bounding box of every output, as wlroots does; the result is then
//! kept on an output like any pointer position.
//!
//! Only clients on Denial's public socket see the global. While the session
//! is locked or the shell is not running, events are dropped: a virtual
//! pointer never unlocks the session. Each device's held buttons are tracked
//! so a press and its release always reach the routes in pairs; Smithay
//! releases what a destroyed device still holds.

use std::collections::{BTreeSet, HashMap};

use smithay::reexports::wayland_server::{Client, DisplayHandle};
use smithay::wayland::virtual_pointer::{
    VirtualPointerBackend, VirtualPointerDevice, VirtualPointerHandler, VirtualPointerManagerState,
};

use super::super::handlers::DenialClientState;
use super::flutter_route::{
    route_absolute_pointer_motion, route_pointer_button, route_relative_pointer_motion,
    route_scroll,
};
use super::*;

/// The global and the buttons each live device holds.
pub(in super::super) struct VirtualPointers {
    _global: VirtualPointerManagerState,
    held: HashMap<VirtualPointerDevice, BTreeSet<u32>>,
}

impl VirtualPointers {
    pub(in super::super) fn new(display: &DisplayHandle) -> Self {
        Self {
            _global: VirtualPointerManagerState::new::<RuntimeState, _>(
                display,
                is_public_session_client,
            ),
            held: HashMap::new(),
        }
    }

    /// Whether a button changes state on `device`. A press of a held button
    /// or a release of a free one would leave the shell and the clients
    /// disagreeing about what is down.
    fn transition(&mut self, device: &VirtualPointerDevice, button: u32, pressed: bool) -> bool {
        let held = self.held.entry(device.clone()).or_default();
        if pressed {
            held.insert(button)
        } else {
            held.remove(&button)
        }
    }
}

/// Connections accepted on Denial's public socket carry this state;
/// compositor-owned clients such as Xwayland do not.
fn is_public_session_client(client: &Client) -> bool {
    client.get_data::<DenialClientState>().is_some()
}

impl VirtualPointerHandler for RuntimeState {
    fn process_virtual_pointer_event(&mut self, event: InputEvent<VirtualPointerBackend>) {
        if self.wayland.is_none() {
            return;
        }
        if route(self, event)
            && let Err(error) = self.frontend_mut().display_handle.flush_clients()
        {
            warn!(%error, "could not flush Wayland clients after virtual pointer input");
        }
    }
}

/// Route one event. Returns whether clients need a flush.
fn route(state: &mut RuntimeState, event: InputEvent<VirtualPointerBackend>) -> bool {
    match event {
        InputEvent::DeviceAdded { .. } => {
            info!("virtual pointer added");
            false
        }
        InputEvent::DeviceRemoved { device } => {
            state.frontend_mut().virtual_pointers.held.remove(&device);
            info!("virtual pointer removed");
            false
        }
        // Released buttons pass even while locked, so a press made before
        // the lock is not left down; the transition drops any other.
        InputEvent::PointerButton { event } => {
            let code = event.button_code();
            let button_state = event.state();
            let pressed = button_state == ButtonState::Pressed;
            if pressed && state.secure_session_locked() {
                return false;
            }
            let device = event.device();
            if !state
                .frontend_mut()
                .virtual_pointers
                .transition(&device, code, pressed)
            {
                return false;
            }
            state.note_user_activity();
            if pressed {
                let frontend = state.frontend_mut();
                let output = frontend.output_id_at(frontend.pointer_location);
                frontend.note_press_output(output);
            }
            route_pointer_button(state, code, button_state, event.time())
        }
        _ if state.secure_session_locked() => false,
        InputEvent::PointerMotion { event } => {
            state.note_user_activity();
            // Deltas are logical pixels; the route takes device units, which
            // it divides by the scene scale.
            let scale = state.frontend().atlas_scale;
            route_relative_pointer_motion(
                state,
                event.delta().upscale(scale),
                event.delta_unaccel().upscale(scale),
                event.time(),
            )
        }
        InputEvent::PointerMotionAbsolute { event } => {
            state.note_user_activity();
            let region = absolute_region(state.frontend(), event.device().output().as_ref());
            let position = absolute_position(region, event.x(), event.y());
            route_absolute_pointer_motion(state, position, event.time())
        }
        InputEvent::PointerAxis { event } => {
            state.note_user_activity();
            route_scroll(state, &event)
        }
        _ => false,
    }
}

/// The logical rectangle absolute motion spans: the named output's, or the
/// bounding box of every output.
fn absolute_region(
    frontend: &WaylandFrontend,
    output: Option<&smithay::output::Output>,
) -> Rectangle<i32, Logical> {
    output
        .and_then(|output| {
            frontend
                .outputs
                .iter()
                .find(|candidate| &candidate.output == output)
        })
        .map(|output| output.logical_geometry)
        .filter(|geometry| geometry.size.w > 0 && geometry.size.h > 0)
        .unwrap_or_else(|| layout_bounds(frontend.outputs.iter().map(|o| o.logical_geometry)))
}

/// The bounding box of the outputs' logical rectangles.
fn layout_bounds(
    outputs: impl IntoIterator<Item = Rectangle<i32, Logical>>,
) -> Rectangle<i32, Logical> {
    outputs
        .into_iter()
        .filter(|geometry| geometry.size.w > 0 && geometry.size.h > 0)
        .reduce(|bounds, geometry| bounds.merge(geometry))
        .unwrap_or_default()
}

/// A position given as fractions (0 to 1) of `region`, in global logical
/// coordinates.
fn absolute_position(region: Rectangle<i32, Logical>, x: f64, y: f64) -> Point<f64, Logical> {
    Point::from((
        f64::from(region.loc.x) + x.clamp(0.0, 1.0) * f64::from(region.size.w),
        f64::from(region.loc.y) + y.clamp(0.0, 1.0) * f64::from(region.size.h),
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rect(x: i32, y: i32, w: i32, h: i32) -> Rectangle<i32, Logical> {
        Rectangle::new(Point::from((x, y)), (w, h).into())
    }

    #[test]
    fn absolute_motion_spans_every_output_when_none_is_named() {
        // A docked phone: its panel at the origin, a monitor to its right.
        let bounds = layout_bounds([rect(0, 0, 1216, 2688), rect(1344, 0, 2880, 1800)]);
        assert_eq!(bounds, rect(0, 0, 4224, 2688));
        assert_eq!(absolute_position(bounds, 0.0, 0.0), Point::from((0.0, 0.0)));
        assert_eq!(
            absolute_position(bounds, 0.5, 0.25),
            Point::from((2112.0, 672.0))
        );
    }

    #[test]
    fn absolute_motion_on_a_named_output_stays_in_its_rectangle() {
        let monitor = rect(1344, 0, 2880, 1800);
        assert_eq!(
            absolute_position(monitor, 0.5, 0.5),
            Point::from((2784.0, 900.0))
        );
        // Out-of-range fractions are kept on the edge.
        assert_eq!(
            absolute_position(monitor, 2.0, -1.0),
            Point::from((4224.0, 0.0))
        );
    }

    #[test]
    fn outputs_without_area_do_not_widen_the_layout() {
        assert_eq!(
            layout_bounds([rect(0, 0, 0, 0), rect(100, 50, 800, 600)]),
            rect(100, 50, 800, 600)
        );
        assert_eq!(layout_bounds([]), Rectangle::default());
    }
}

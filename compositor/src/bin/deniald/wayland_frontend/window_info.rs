use super::{WaylandFrontend, managed_window::ManagedWindow};
use crate::output_control::windows::{Snapshot, WindowInfo};
use smithay::reexports::wayland_server::Resource;
use smithay::wayland::seat::WaylandFocus;

impl WaylandFrontend {
    pub(crate) fn window_snapshot(&self, power_off_disabled: bool) -> Snapshot {
        let focus = self
            .seat
            .get_keyboard()
            .and_then(|keyboard| keyboard.current_focus());
        let focused = focus
            .as_ref()
            .and_then(|target| target.wl_surface())
            .and_then(|surface| self.owning_toplevel_surface(&surface));
        let windows = self
            .space
            .elements()
            .filter_map(|window| {
                let root = self.window_root_surface(window)?;
                let managed = ManagedWindow::new(window)?;
                #[cfg(feature = "xwayland")]
                if window
                    .x11_surface()
                    .is_some_and(|surface| surface.is_override_redirect())
                {
                    return None;
                }
                let (title, app_id) = managed.metadata();
                let minimized = self.surface_is_minimized(&root.id());
                let output = self
                    .managed_layout_space(window)
                    .and_then(|space| self.outputs.iter().find(|entry| entry.id == space.output))
                    .or_else(|| self.output_for_geometry(self.window_geometry_target(window)))
                    .map(|entry| entry.output.name());
                Some(WindowInfo {
                    id: self.surface_id(&root)?.to_string(),
                    pid: self.window_pid(window).filter(|pid| *pid > 0),
                    title,
                    app_id,
                    output,
                    focused: !minimized && focused.as_ref() == Some(&root),
                    fullscreen: self.managed_window_presentation(window).fullscreen,
                    minimized,
                    paused: self.callbacks_paused(&root.id()),
                })
            })
            .collect();
        let game = self
            .frame_timeline
            .current_game()
            .and_then(|(root, key)| Some((self.surface_id(root)?, key)));
        Snapshot::new(
            windows,
            self.active_idle_windows(),
            self.portal_idle_inhibit,
            power_off_disabled,
            game,
        )
    }
}

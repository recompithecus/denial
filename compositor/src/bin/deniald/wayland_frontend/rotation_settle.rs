//! Whether the windows on screen have caught up with an output rotation.

use super::managed_window::ManagedWindow;
use super::*;

impl WaylandFrontend {
    /// Whether a window the user sees still owes a commit for a configure
    /// Denial sent it, such as the new size after a rotation. Minimized
    /// windows and windows under the lock screen are paused and never count.
    pub(crate) fn visible_windows_resizing(&self) -> bool {
        self.space.elements().any(|window| {
            let Some(root) = self.window_root_surface(window) else {
                return false;
            };
            let Some(id) = self.window_id_for_surface(&root.id()) else {
                return false;
            };
            let id = id.get();
            !self.window_is_minimized(id)
                && !self.window_covered(window)
                && (!self.input_visibility_known || self.window_id_is_visible(id))
                && ManagedWindow::new(window)
                    .is_some_and(|managed| managed.geometry_configure_in_flight())
        })
    }
}

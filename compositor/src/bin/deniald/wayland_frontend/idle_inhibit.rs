//! What holds idling off: `zwp_idle_inhibit_manager_v1` for visible client
//! surfaces and, each behind its `power` switch, the focused full-screen
//! window and media playback (`media_playback.rs`).

use std::collections::HashMap;

use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::backend::ObjectId;
use smithay::reexports::wayland_server::protocol::wl_surface::WlSurface;
use smithay::wayland::idle_inhibit::{IdleInhibitHandler, IdleInhibitManagerState};
use smithay::wayland::seat::WaylandFocus;

use super::super::idle_policy::IdleInhibition;
use super::{RuntimeState, WaylandFrontend};

#[derive(Debug)]
pub(super) struct IdleInhibitors {
    _manager: IdleInhibitManagerState,
    surfaces: HashMap<ObjectId, InhibitingSurface>,
    /// A media player plays (`media_playback.rs`).
    media_playing: bool,
    /// Whether idle clients last heard that idling is inhibited.
    notified: bool,
}

#[derive(Debug)]
struct InhibitingSurface {
    surface: WlSurface,
    count: usize,
}

impl IdleInhibitors {
    pub(super) fn new(display: &smithay::reexports::wayland_server::DisplayHandle) -> Self {
        Self {
            _manager: IdleInhibitManagerState::new::<RuntimeState>(display),
            surfaces: HashMap::new(),
            media_playing: false,
            notified: false,
        }
    }

    fn inhibit(&mut self, surface: WlSurface) {
        let object_id = surface.id();
        self.surfaces
            .entry(object_id)
            .and_modify(|entry| entry.count = entry.count.saturating_add(1))
            .or_insert(InhibitingSurface { surface, count: 1 });
    }

    fn uninhibit(&mut self, surface: &WlSurface) {
        let object_id = surface.id();
        let remove = self.surfaces.get_mut(&object_id).is_some_and(|entry| {
            entry.count = entry.count.saturating_sub(1);
            entry.count == 0
        });
        if remove {
            self.surfaces.remove(&object_id);
        }
    }

    pub(super) fn remove_surface(&mut self, surface: &WlSurface) {
        self.surfaces.remove(&surface.id());
    }

    pub(super) fn live_surfaces(&self) -> impl Iterator<Item = (&WlSurface, usize)> {
        self.surfaces
            .values()
            .filter(|entry| entry.surface.is_alive())
            .map(|entry| (&entry.surface, entry.count))
    }

    fn prune(&mut self) {
        self.surfaces
            .retain(|_, entry| entry.count > 0 && entry.surface.is_alive());
    }
}

impl WaylandFrontend {
    pub(super) fn invalidate_idle_inhibition(&mut self) {
        self.idle_inhibition_dirty = true;
        // What idling sees on screen is what bypass charging follows.
        self.charge_hold_dirty = true;
    }

    /// Whether windows were shown, hidden, opened or closed since the last
    /// call: bypass charging then looks again at which apps are on screen.
    pub(crate) fn take_charge_hold_dirty(&mut self) -> bool {
        std::mem::take(&mut self.charge_hold_dirty)
    }

    /// Whether a window of one of `settings`' apps is on screen: not
    /// minimized, not under the lock screen, and shown where it is.
    pub(crate) fn charge_hold_app_shown(
        &self,
        settings: &crate::charge_hold::ChargingSettings,
    ) -> bool {
        self.space.elements().any(|window| {
            let named = super::managed_window::ManagedWindow::new(window)
                .and_then(|managed| managed.identity())
                .is_some_and(|identity| settings.names(identity.app_id()));
            if !named || self.window_covered(window) {
                return false;
            }
            let Some(root) = self.window_root_surface(window) else {
                return false;
            };
            !self.surface_is_minimized(&root.id())
                && self
                    .surface_id(&root)
                    .is_some_and(|window_id| self.window_expects_sample(window_id))
        })
    }

    /// Whether a media player plays.
    pub(crate) fn set_media_playing(&mut self, playing: bool) {
        self.idle_inhibitors.media_playing = playing;
    }

    /// Whether anything holds idling off: see [`Self::idle_inhibition`].
    pub(crate) fn idle_inhibited(&mut self) -> bool {
        self.idle_inhibition() != IdleInhibition::None
    }

    /// What holds idling off: a visible window or an app through D-Bus that
    /// asks and, each with its switch on, the focused full-screen window or a media player that
    /// plays. Playback needs no screen, so it lights none.
    pub(crate) fn idle_inhibition(&mut self) -> IdleInhibition {
        let inhibition = if self.apps_inhibit_idle()
            || (self.settings.inhibit_idle_while_fullscreen()
                && self.shown_fullscreen_focus().is_some())
        {
            IdleInhibition::Wake
        } else if self.idle_inhibitors.media_playing
            && self.settings.inhibit_idle_while_media_plays()
        {
            IdleInhibition::Hold
        } else {
            IdleInhibition::None
        };
        let inhibited = inhibition != IdleInhibition::None;
        if std::mem::replace(&mut self.idle_inhibitors.notified, inhibited) != inhibited {
            // Idle clients see the same inhibition as Denial's own display power.
            self.idle_notifier.set_is_inhibited(inhibited);
        }
        inhibition
    }

    /// Whether a mapped, visible client surface, or an app through D-Bus,
    /// currently asks Denial to keep the displays awake. Hidden/minimized
    /// videos do not inhibit DPMS; D-Bus inhibitors name no window.
    fn apps_inhibit_idle(&mut self) -> bool {
        if !self.idle_inhibition_dirty {
            return self.idle_inhibition_cached;
        }
        self.idle_inhibitors.prune();
        let inhibited = self.portal_idle_inhibit
            || self.idle_inhibitors.surfaces.values().any(|entry| {
                let Some(root) = self.owning_toplevel_surface(&entry.surface) else {
                    return false;
                };
                if self.surface_is_minimized(&root.id()) {
                    return false;
                }
                self.surface_id(&root)
                    .is_some_and(|window_id| self.window_expects_sample(window_id))
            });
        self.idle_inhibition_cached = inhibited;
        self.idle_inhibition_dirty = false;
        inhibited
    }

    /// The root surface of the window with keyboard focus while it is full
    /// screen and shows: see [`FocusedWindow::holds_idle_off`].
    fn shown_fullscreen_focus(&self) -> Option<WlSurface> {
        let focus = self.seat.get_keyboard()?.current_focus()?;
        let surface = focus.wl_surface()?;
        let root = self.owning_toplevel_surface(&surface)?;
        let window = self.window_for_root_surface(&root)?;
        let focused = FocusedWindow {
            fullscreen: self.managed_window_presentation(&window).fullscreen,
            minimized: self.surface_is_minimized(&root.id()),
            covered: self.window_covered(&window),
            shown: self
                .surface_id(&root)
                .is_some_and(|window_id| self.window_expects_sample(window_id)),
            lit: self
                .output_for_geometry(self.window_geometry_target(&window))
                .is_some_and(|output| output.powered),
        };
        focused.holds_idle_off().then_some(root)
    }

    /// Hold idling off for an app that asked through D-Bus, or stop.
    pub(crate) fn set_portal_idle_inhibit(&mut self, inhibit: bool) {
        if std::mem::replace(&mut self.portal_idle_inhibit, inhibit) != inhibit {
            self.invalidate_idle_inhibition();
        }
    }

    /// Whether a visible window on the phone, or an app through D-Bus,
    /// holds idling off; with its switch on, the focused full-screen window
    /// there too.
    pub(crate) fn phone_idle_inhibited(&mut self) -> bool {
        if self.settings.inhibit_idle_while_fullscreen()
            && self
                .shown_fullscreen_focus()
                .is_some_and(|root| self.root_on_phone(&root.id()))
        {
            return true;
        }
        self.idle_inhibitors.prune();
        self.portal_idle_inhibit
            || self.idle_inhibitors.surfaces.values().any(|entry| {
                let Some(root) = self.owning_toplevel_surface(&entry.surface) else {
                    return false;
                };
                !self.surface_is_minimized(&root.id())
                    && self.root_on_phone(&root.id())
                    && self
                        .surface_id(&root)
                        .is_some_and(|window_id| self.window_expects_sample(window_id))
            })
    }
}

/// What decides whether the window with keyboard focus holds idling off
/// while `power.inhibitWhileFullscreen` is on.
#[derive(Clone, Copy, Debug)]
struct FocusedWindow {
    fullscreen: bool,
    minimized: bool,
    /// Under the lock screen.
    covered: bool,
    /// The shell shows it: not behind another window or the overview.
    shown: bool,
    /// Its output's screen is on.
    lit: bool,
}

impl FocusedWindow {
    /// Only a full-screen window that is in sight counts.
    fn holds_idle_off(self) -> bool {
        self.fullscreen && !self.minimized && !self.covered && self.shown && self.lit
    }
}

impl IdleInhibitHandler for RuntimeState {
    fn inhibit(&mut self, surface: WlSurface) {
        if let Some(frontend) = self.wayland.as_mut() {
            frontend.idle_inhibitors.inhibit(surface);
            frontend.invalidate_idle_inhibition();
        }
    }

    fn uninhibit(&mut self, surface: WlSurface) {
        if let Some(frontend) = self.wayland.as_mut() {
            frontend.idle_inhibitors.uninhibit(&surface);
            frontend.invalidate_idle_inhibition();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::FocusedWindow;

    #[test]
    fn only_a_fullscreen_window_in_sight_holds_idle_off() {
        let in_sight = FocusedWindow {
            fullscreen: true,
            minimized: false,
            covered: false,
            shown: true,
            lit: true,
        };
        assert!(in_sight.holds_idle_off());
        for out_of_sight in [
            FocusedWindow {
                fullscreen: false,
                ..in_sight
            },
            FocusedWindow {
                minimized: true,
                ..in_sight
            },
            FocusedWindow {
                covered: true,
                ..in_sight
            },
            FocusedWindow {
                shown: false,
                ..in_sight
            },
            FocusedWindow {
                lit: false,
                ..in_sight
            },
        ] {
            assert!(!out_of_sight.holds_idle_off(), "{out_of_sight:?}");
        }
    }
}

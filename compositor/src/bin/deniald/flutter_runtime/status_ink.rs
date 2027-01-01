//! The colour under the phone's status bar where Denial renders with GLES.
//!
//! The bar picks its ink from backdrop samples, which only Stagecraft takes.
//! Without them the shell falls back to the window's status colour. The strip
//! behind the bar repeats one texel of the app's image, so on GLES deniald
//! reads that texel back and sends it with the window.
//!
//! This file decides which image is read and when. The raster thread draws
//! the texel into a small target of its own and reads it once the GPU is done
//! (`renderer/handler/status_image.rs`): nothing waits for the GPU. A window
//! is read when what it shows changed, at most once per `INTERVAL`, and one
//! read runs at a time. A still screen reads nothing.

use super::*;

/// The shortest time between two reads of one window, the interval the shell
/// asks backdrop samples at.
const INTERVAL: Duration = Duration::from_millis(250);
/// How long a drawn texel is left to the GPU before the raster thread looks.
const READ_DELAY: Duration = Duration::from_millis(8);
/// A colour within this many steps of the published one, on every channel, is
/// not published: an app that animates does not wake Dart for it.
const SAME_COLOR_STEPS: u8 = 8;

/// What the raster thread made of the last texel it was asked for.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum StatusSample {
    /// The GPU has not drawn it yet.
    Pending,
    /// Its straight ARGB, or `None` when the image could not be read.
    Read(Option<u32>),
}

/// The next thing the raster thread should do.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum Step {
    Nothing,
    Draw(i64),
    Read,
}

#[derive(Debug)]
struct Watched {
    texture_id: i64,
    /// The image version read last.
    seen: Option<u64>,
    due: Option<Instant>,
    color: Option<u32>,
}

#[derive(Debug)]
struct Reading {
    window_id: u64,
    /// When to look at the texel; `None` while the raster thread looks.
    at: Option<Instant>,
}

#[derive(Debug, Default)]
pub(super) struct StatusInk {
    /// Only without Stagecraft: its backdrop samples answer the shell.
    enabled: bool,
    /// The shell shows its phone layout, which has the status bar.
    mobile: bool,
    windows: HashMap<u64, Watched>,
    reading: Option<Reading>,
    wake: Option<Instant>,
}

/// The image that shows at the window's top left corner, under the bar.
fn status_texture(window: &wire::WindowDescription) -> Option<i64> {
    if window.content_kind != wire::WindowContentKind::SurfaceTree || window.minimized {
        return None;
    }
    let texture_id = match window.client_texture {
        Some(client) => client.texture_id,
        None => window
            .surfaces
            .iter()
            .filter(|surface| {
                surface.popup_root_surface_id == 0
                    && surface.texture_id > 0
                    && surface.surface_width > 0.0
                    && surface.surface_height > 0.0
                    && surface.surface_x <= window.surface_x
                    && surface.surface_y <= window.surface_y
            })
            .max_by_key(|surface| surface.composition_order)
            .map_or(window.texture_id, |surface| surface.texture_id),
    };
    i64::try_from(texture_id).ok().filter(|id| *id > 0)
}

fn same_color(a: u32, b: u32) -> bool {
    a.to_be_bytes()
        .into_iter()
        .zip(b.to_be_bytes())
        .all(|(a, b)| a.abs_diff(b) < SAME_COLOR_STEPS)
}

impl StatusInk {
    pub(super) fn new(enabled: bool) -> Self {
        Self {
            enabled,
            ..Self::default()
        }
    }

    /// The shell's layout; the scene that follows a change carries it on.
    pub(super) fn set_mobile(&mut self, mobile: bool, windows: &[wire::WindowDescription]) {
        if self.mobile != mobile {
            self.mobile = mobile;
            self.watch(windows);
        }
    }

    /// Follows `windows`: a window keeps its colour and its schedule while it
    /// is open, and a closed or minimized one is forgotten.
    fn watch(&mut self, windows: &[wire::WindowDescription]) {
        let mut old = mem::take(&mut self.windows);
        if !self.enabled || !self.mobile {
            return;
        }
        for window in windows {
            let Some(texture_id) = status_texture(window) else {
                continue;
            };
            let mut watched = old.remove(&window.window_id).unwrap_or(Watched {
                texture_id,
                seen: None,
                due: None,
                color: None,
            });
            if watched.texture_id != texture_id {
                watched.texture_id = texture_id;
                watched.seen = None;
            }
            self.windows.insert(window.window_id, watched);
        }
    }

    /// Follows the windows about to be published and gives each its colour.
    pub(super) fn publish(&mut self, windows: &mut [wire::WindowDescription]) {
        if !self.enabled {
            return;
        }
        self.watch(windows);
        for window in windows {
            window.status_color = self
                .windows
                .get(&window.window_id)
                .and_then(|watched| watched.color);
        }
    }

    pub(super) fn deadline(&self) -> Option<Instant> {
        self.wake
    }

    /// What to do now. `version` names what an image shows, `None` before it
    /// is first drawn.
    fn step(&mut self, now: Instant, version: impl Fn(i64) -> Option<u64>) -> Step {
        self.wake = None;
        if let Some(reading) = &mut self.reading {
            match reading.at {
                Some(at) if at <= now => {
                    reading.at = None;
                    return Step::Read;
                }
                at => self.wake = at,
            }
            return Step::Nothing;
        }
        let next = self
            .windows
            .iter()
            .filter_map(|(window_id, watched)| {
                let version = version(watched.texture_id)?;
                (watched.seen != Some(version))
                    .then(|| (watched.due.unwrap_or(now), *window_id, version))
            })
            .min();
        let Some((due, window_id, version)) = next else {
            return Step::Nothing;
        };
        if due > now {
            self.wake = Some(due);
            return Step::Nothing;
        }
        let Some(watched) = self.windows.get_mut(&window_id) else {
            return Step::Nothing;
        };
        watched.seen = Some(version);
        watched.due = Some(now + INTERVAL);
        self.reading = Some(Reading {
            window_id,
            at: Some(now + READ_DELAY),
        });
        self.wake = Some(now + READ_DELAY);
        Step::Draw(watched.texture_id)
    }

    /// Takes the raster thread's answer; the window whose colour changed.
    fn receive(&mut self, sample: StatusSample, now: Instant) -> Option<u64> {
        let color = match sample {
            StatusSample::Pending => {
                if let Some(reading) = &mut self.reading {
                    reading.at = Some(now + READ_DELAY);
                }
                return None;
            }
            StatusSample::Read(color) => color,
        };
        let window_id = self.reading.take()?.window_id;
        let color = color?;
        let watched = self.windows.get_mut(&window_id)?;
        if watched.color.is_some_and(|old| same_color(old, color)) {
            return None;
        }
        watched.color = Some(color);
        Some(window_id)
    }
}

impl FlutterRuntime {
    /// Reads the colour under the status bar where it is due. Returns the
    /// window to publish again because its colour changed.
    pub fn service_status_ink(&mut self, now: Instant) -> Option<u64> {
        if !self.status_ink.enabled {
            return None;
        }
        let engine = self.host.as_ref()?.engine();
        let changed = self
            .handler
            .take_status_sample()
            .and_then(|sample| self.status_ink.receive(sample, now));
        let step = self
            .status_ink
            .step(now, |texture_id| self.handler.image_version(texture_id));
        if step == Step::Nothing {
            return changed;
        }
        let handler = Arc::downgrade(&self.handler);
        if let Err(error) = engine.post_render_thread_task(Box::new(move || {
            let Some(handler) = handler.upgrade() else {
                return;
            };
            match step {
                Step::Draw(texture_id) => handler.draw_status_texel(texture_id),
                Step::Read => handler.read_status_texel(),
                Step::Nothing => {}
            }
        })) {
            warn!(%error, "could not read the colour under the status bar");
            self.status_ink.receive(StatusSample::Read(None), now);
        }
        changed
    }
}

#[cfg(test)]
#[path = "status_ink/tests.rs"]
mod tests;

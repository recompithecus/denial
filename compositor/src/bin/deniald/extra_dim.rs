//! Extra dim (`appearance.extraDim`): the shell's brightness slider goes on
//! below the backlight's lowest level into software dimming. A phone dimmed
//! that far for the dark is hard to read in daylight, so when its screen
//! turns on in bright light, the dimming goes back to none and the slider
//! rests where the backlight's range begins.

use std::time::{Duration, Instant};

use denial_core::topology::OutputId;
use tracing::info;

use super::RuntimeState;
use super::automatic_brightness::{self, Light};
use super::kms_state::Scanout;

/// The light, in lux, in which a screen that turns on gives up its extra
/// dim. Rooms read from about 50 to 500 lux (asama read 93 lux indoors at
/// midday); daylight outdoors starts about 1,000, where automatic
/// brightness already takes the panel past half.
pub(super) const BRIGHT_LUX: f64 = 1_000.0;

/// How long after the screen turns on a reading still counts as the light
/// it turned on in.
const SETTLE: Duration = Duration::from_secs(5);

#[derive(Default)]
pub(super) struct ExtraDimReset {
    /// The settings revision `on` was read from.
    revision: Option<u64>,
    on: bool,
    /// The panel that was lit at the last step.
    lit: Option<OutputId>,
    /// The dimmed panel that turned on, and when, until the light is known.
    waiting: Option<(OutputId, Instant)>,
    reading: Option<Light>,
    /// The panel whose dimming goes back to none.
    reset: Option<OutputId>,
}

impl ExtraDimReset {
    pub(super) fn note(&mut self, light: Light) {
        self.reading = Some(light);
    }

    /// The panel whose software dimming must go back to none, once.
    pub(super) fn take_reset(&mut self) -> Option<OutputId> {
        self.reset.take()
    }

    /// Follows the lit panel and the light; returns whether it needs the
    /// light sensor. `dimmed` says whether a panel has software dimming.
    fn step(
        &mut self,
        lit: Option<OutputId>,
        now: Instant,
        dimmed: impl FnOnce(OutputId) -> bool,
    ) -> bool {
        let reading = self.reading.take();
        let turned_on = lit.filter(|_| lit != self.lit);
        self.lit = lit;
        if !self.on || lit.is_none() {
            self.waiting = None;
            return false;
        }
        if let Some(panel) = turned_on {
            self.waiting = dimmed(panel).then_some((panel, now));
        }
        let Some((panel, since)) = self.waiting else {
            return false;
        };
        if now.saturating_duration_since(since) > SETTLE {
            self.waiting = None;
            return false;
        }
        if let Some(Light(Some(lux))) = reading
            && lux >= BRIGHT_LUX
        {
            info!(lux, "the screen turned on in bright light; extra dim off");
            self.waiting = None;
            self.reset = Some(panel);
            return false;
        }
        true
    }
}

/// Returns whether the reset needs the light sensor now: from the moment a
/// dimmed panel lights until its light is known.
pub(super) fn synchronize(scanouts: &[Scanout], events: &mut RuntimeState) -> bool {
    let settings = &events.frontend().settings;
    let revision = settings.revision();
    if events.extra_dim.revision != Some(revision) {
        let on = settings.extra_dim();
        let state = &mut events.extra_dim;
        state.revision = Some(revision);
        state.on = on;
    }
    let lit = automatic_brightness::lit_panel(scanouts, events).map(|panel| panel.output.id);
    let gamma = &events.gamma_control;
    events.extra_dim.step(lit, Instant::now(), |panel| {
        gamma
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
            .internal_level(panel)
            < 1.0
    })
}

#[cfg(test)]
mod tests {
    use super::super::system_sensor::Reading;
    use super::*;

    const PANEL: OutputId = OutputId(1);

    fn on() -> ExtraDimReset {
        ExtraDimReset {
            on: true,
            ..ExtraDimReset::default()
        }
    }

    #[test]
    fn a_dimmed_screen_turning_on_in_daylight_drops_its_dimming() {
        let start = Instant::now();
        let mut reset = on();
        assert!(reset.step(Some(PANEL), start, |_| true));
        reset.note(Light::read(BRIGHT_LUX * 3.0));
        assert!(!reset.step(Some(PANEL), start, |_| true));
        assert_eq!(reset.take_reset(), Some(PANEL));
        assert_eq!(reset.take_reset(), None);
        // Once decided, it waits for the next time the screen turns on.
        reset.note(Light::read(BRIGHT_LUX * 3.0));
        assert!(!reset.step(Some(PANEL), start, |_| true));
        assert_eq!(reset.take_reset(), None);
    }

    #[test]
    fn a_room_keeps_the_dimming() {
        let start = Instant::now();
        let mut reset = on();
        reset.step(Some(PANEL), start, |_| true);
        reset.note(Light::read(93.0));
        assert!(reset.step(Some(PANEL), start, |_| true));
        assert_eq!(reset.take_reset(), None);
    }

    #[test]
    fn only_the_light_it_turned_on_in_counts() {
        let start = Instant::now();
        let mut reset = on();
        reset.step(Some(PANEL), start, |_| true);
        reset.note(Light::read(BRIGHT_LUX * 3.0));
        let later = start + SETTLE + Duration::from_millis(1);
        assert!(!reset.step(Some(PANEL), later, |_| true));
        assert_eq!(reset.take_reset(), None);
    }

    #[test]
    fn nothing_without_a_reading_the_switch_or_dimming() {
        let start = Instant::now();
        // No reading: the sensor stays wanted, and nothing changes.
        let mut reset = on();
        assert!(reset.step(Some(PANEL), start, |_| true));
        reset.note(Light::NONE);
        assert!(reset.step(Some(PANEL), start, |_| true));
        assert_eq!(reset.take_reset(), None);
        // The switch off.
        let mut off = ExtraDimReset::default();
        off.note(Light::read(BRIGHT_LUX * 3.0));
        assert!(!off.step(Some(PANEL), start, |_| true));
        assert_eq!(off.take_reset(), None);
        // A screen without dimming does not need the sensor.
        let mut undimmed = on();
        assert!(!undimmed.step(Some(PANEL), start, |_| false));
    }

    #[test]
    fn the_screen_turning_off_stops_the_wait() {
        let start = Instant::now();
        let mut reset = on();
        reset.step(Some(PANEL), start, |_| true);
        assert!(!reset.step(None, start, |_| true));
        reset.note(Light::read(BRIGHT_LUX * 3.0));
        assert!(!reset.step(None, start, |_| true));
        assert_eq!(reset.take_reset(), None);
        // It turns on again: a new wait.
        assert!(reset.step(Some(PANEL), start, |_| true));
    }
}

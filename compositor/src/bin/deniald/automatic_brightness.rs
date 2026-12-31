//! The built-in panel's brightness follows the light around the device, while
//! `display.automaticBrightness` is on. The brightness worker knows how bright
//! a panel should be in which light; here the light sensor runs while the
//! panel is lit, and its readings go there.

use std::time::Instant;

use tracing::info;

use super::RuntimeState;
use super::kms_state::Scanout;
use super::output_policy;
use super::system_sensor::{ProxySensor, Reading, SystemSensor};

/// The light around the device in lux, where a sensor reads it.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct Light(Option<f64>, Option<Instant>);

impl Light {
    pub(super) fn sample(self) -> Option<(f64, Instant)> {
        self.0.zip(self.1)
    }
}

impl Reading for Light {
    const SENSOR: &'static str = "light";
    const PRESENT: &'static str = "HasLight";
    const PROPERTY: &'static str = "Light";
    // Some sensors read in their own units, which no lux curve fits.
    const PROXY: ProxySensor = ProxySensor {
        claim: "ClaimLight",
        release: "ReleaseLight",
        present: "HasAmbientLight",
        property: "LightLevel",
        requires: Some(("LightLevelUnit", "lux")),
    };
    const NONE: Self = Self(None, None);

    type Value = f64;

    fn read(lux: f64) -> Self {
        if lux.is_finite() && lux >= 0.0 {
            Self(Some(lux), Some(Instant::now()))
        } else {
            Self::NONE
        }
    }

    fn cached(self) -> Self {
        Self(self.0, None)
    }

    /// The eye judges light by ratio. A quarter more or less is the least
    /// that moves the panel, so a sensor's noise never does.
    fn differs(self, last: Self) -> bool {
        // A fresh sample must reach the wake check even if the cache was close.
        if self.1.is_some() && last.1.is_none() {
            return true;
        }
        match (self.0, last.0) {
            (Some(lux), Some(last)) => (lux.ln_1p() - last.ln_1p()).abs() >= 0.22,
            _ => true,
        }
    }
}

#[derive(Default)]
pub(super) struct AutomaticBrightness {
    /// The settings revision `on` was read from.
    revision: Option<u64>,
    on: bool,
    reading: Option<Light>,
}

impl AutomaticBrightness {
    pub(super) fn note(&mut self, light: Light) {
        self.reading = Some(light);
    }
}

/// The built-in panel while it is lit for the user: not for an always-on
/// refresh, nor for the fingerprint sensor alone.
pub(super) fn lit_panel<'a>(scanouts: &'a [Scanout], events: &RuntimeState) -> Option<&'a Scanout> {
    scanouts
        .iter()
        .find(|scanout| output_policy::is_internal_panel(&scanout.output.name))
        .filter(|panel| {
            panel.powered
                && !events.ambient_display.refreshing(panel.output.id)
                && !events.fingerprint.exclusive_for(panel.output.id)
        })
}

/// `also_wanted`: something else follows the light sensor too.
pub(super) fn synchronize(
    sensor: &SystemSensor,
    scanouts: &[Scanout],
    events: &mut RuntimeState,
    also_wanted: bool,
) {
    let settings = &events.frontend().settings;
    let revision = settings.revision();
    let mut turned_off = false;
    if events.automatic_brightness.revision != Some(revision) {
        let on = settings.automatic_brightness();
        let state = &mut events.automatic_brightness;
        state.revision = Some(revision);
        if state.on != on {
            info!(on, "automatic brightness");
        }
        turned_off = state.on && !on;
        state.on = on;
    }
    let on = events.automatic_brightness.on;
    let reading = events.automatic_brightness.reading.take();
    sensor.set_wanted(sensor_wanted(
        on,
        lit_panel(scanouts, events).is_some(),
        also_wanted,
    ));
    if !on && !turned_off {
        return;
    }
    let panel = scanouts
        .iter()
        .find(|scanout| output_policy::is_internal_panel(&scanout.output.name));
    let target = if turned_off {
        Some(None)
    } else if let Some(Light(Some(lux), _)) = reading {
        Some(Some(lux))
    } else {
        None
    };
    let Some(lux) = target else {
        return;
    };
    let Some(((panel, monitor_id), controls)) = panel
        .and_then(|panel| Some((panel, i64::try_from(panel.output.id.0).ok()?)))
        .zip(events.system_controls.as_ref())
    else {
        return;
    };
    controls.follow_light(panel.output.name.clone(), monitor_id, lux);
}

fn sensor_wanted(automatic: bool, lit: bool, wake_pending: bool) -> bool {
    (automatic && lit) || wake_pending
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_wake_check_borrows_the_sensor_without_turning_on_automatic_brightness() {
        for automatic in [false, true] {
            assert!(sensor_wanted(automatic, true, true));
            assert_eq!(sensor_wanted(automatic, true, false), automatic);
            assert!(!sensor_wanted(automatic, false, false));
        }
    }

    #[test]
    fn cached_lux_is_only_for_automatic_brightness() {
        let cached = Light::read(2000.0).cached();
        assert_eq!(cached.0, Some(2000.0));
        assert_eq!(cached.sample(), None);
        assert!(Light::read(2000.0).differs(cached));
    }

    #[test]
    fn noise_moves_nothing_and_a_lamp_does() {
        assert!(!Light::read(105.0).differs(Light::read(100.0)));
        assert!(!Light::read(0.1).differs(Light::read(0.0)));
        assert!(Light::read(200.0).differs(Light::read(100.0)));
        assert!(Light::read(100.0).differs(Light::NONE));
        assert_eq!(Light::read(f64::NAN), Light::NONE);
    }
}

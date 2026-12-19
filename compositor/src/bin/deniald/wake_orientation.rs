//! A panel that turns with the device wakes in the way it is held now, not
//! the way it was held when it went dark.
//!
//! The orientation sensor is released while the panel is dark, and the
//! device may turn meanwhile. A wake therefore claims the sensor first and
//! holds the panel dark until one fresh reading arrives, then lights it in
//! that rotation, without the turn. A sensor that does not answer within
//! [`WAKE_BOUND`] does not keep the panel dark: it lights as it was.
//!
//! steinerd keeps its last orientation through a release and reports a new
//! one only after the device has held it for 300 ms, longer than a wake
//! should wait. So the wake also claims the accelerometer and reads which
//! edge points up from its first vector, by steinerd's own rule. steinerd
//! stays the judge: when it does not report the same edge within
//! [`CONFIRM_BOUND`], the panel returns to the edge it reports.
//! iio-sensor-proxy offers no vector, and its claim already returns a fresh
//! orientation, so there the wake waits for nothing more.

use std::collections::BTreeMap;
use std::time::{Duration, Instant};

use denial_core::topology::OutputId;
use tracing::info;

use super::RuntimeState;
use super::kms_state::Scanout;
use super::orientation_sensor::{self, Orientation};
use super::output_topology;
use super::system_sensor::{ProxySensor, Reading};

/// How long a wake waits for the first fresh reading. On a RedMagic 11 Pro
/// (steinerd, Snapdragon sensor core, LSM6DSV), the first accelerometer
/// vector arrived 15 to 51 ms after a cold claim (median 40 ms, 20 claims),
/// and the next one 34 ms later. The bound covers the slowest claim plus
/// one lost vector (85 ms) and the orientation claim made just before it,
/// so a sensor that does not answer costs a wake at most this.
pub(super) const WAKE_BOUND: Duration = Duration::from_millis(100);

/// How long steinerd has to agree with the first vector: its 300 ms settle,
/// counted from that vector, one 34 ms accelerometer period until it
/// reports, and room for the D-Bus hop and a lost vector.
pub(super) const CONFIRM_BOUND: Duration = Duration::from_millis(450);

/// steinerd's rule: below this tilt from flat, no edge points up.
const MIN_TILT_DEGREES: f64 = 25.0;
/// steinerd's rule: the current edge holds until the device turns this far
/// past the diagonal.
const HYSTERESIS_DEGREES: f64 = 15.0;

/// The accelerometer's reading in the screen's frame: x to the right, y to
/// the top edge, z out of the glass. Upright in portrait it reads about +9.8
/// on y. steinerd alone offers it.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct Gravity(pub(super) Option<[f64; 3]>);

impl Reading for Gravity {
    const SENSOR: &'static str = "accel";
    const PRESENT: &'static str = "HasAccel";
    const PROPERTY: &'static str = "Acceleration";
    const PROXY: Option<ProxySensor> = None;
    const NONE: Self = Self(None);
    // The vector the last claim ended on is not where the device is now.
    const STARTS_WITH_LAST: bool = false;

    type Value = (f64, f64, f64);

    fn read((x, y, z): (f64, f64, f64)) -> Self {
        Self(Some([x, y, z]))
    }
}

/// The edge pointing up in `vector`, by steinerd's rule; `None` when the
/// device lies too flat to have one. Near a diagonal, `current` wins.
pub(super) fn edge_up([x, y, z]: [f64; 3], current: Orientation) -> Option<Orientation> {
    let g = (x * x + y * y + z * z).sqrt();
    if g < 1.0 {
        return None;
    }
    if (x.hypot(y) / g).asin().to_degrees() < MIN_TILT_DEGREES {
        return None;
    }
    // Clockwise from the top edge: the edge the reading points to.
    let angle = x.atan2(y).to_degrees().rem_euclid(360.0);
    if let Some(held) = degrees(current)
        && distance(angle, held) <= 45.0 + HYSTERESIS_DEGREES
    {
        return Some(current);
    }
    Some(match ((angle + 45.0) / 90.0) as u32 % 4 {
        0 => Orientation::Normal,
        1 => Orientation::RightUp,
        2 => Orientation::BottomUp,
        _ => Orientation::LeftUp,
    })
}

fn degrees(orientation: Orientation) -> Option<f64> {
    match orientation {
        Orientation::Undefined => None,
        Orientation::Normal => Some(0.0),
        Orientation::RightUp => Some(90.0),
        Orientation::BottomUp => Some(180.0),
        Orientation::LeftUp => Some(270.0),
    }
}

fn distance(a: f64, b: f64) -> f64 {
    let d = (a - b).rem_euclid(360.0);
    d.min(360.0 - d)
}

/// Where the first fresh reading of a wake stands.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
enum Fresh {
    #[default]
    None,
    /// The sensors are claimed; no fresh reading came yet.
    Waiting { since: Instant },
    /// The panel takes the edge of the first vector; steinerd has until
    /// `until` to report it too.
    Confirming {
        estimate: Orientation,
        until: Instant,
    },
}

/// One wake's wait for a fresh orientation, and the sensor's verdict.
#[derive(Debug, Default)]
pub(super) struct WakeOrientation {
    /// When a held wake lights anyway.
    held_until: Option<Instant>,
    fresh: Fresh,
    /// The last valid orientation the sensor service reported.
    reported: Option<Orientation>,
    /// Whether the applied rotation is the requested one.
    settled: bool,
    /// A hold began since the last [`Self::take_began`].
    began: bool,
}

impl WakeOrientation {
    /// Whether the wake of an output the sensor turns waits dark. `follows`
    /// says the sensor decides its rotation now. Only a sensor that read
    /// once since the session started holds a wake.
    fn hold(&mut self, follows: bool, now: Instant) -> bool {
        if !follows {
            self.release();
            return false;
        }
        let Some(until) = self.held_until else {
            if self.reported.is_none() {
                return false;
            }
            self.held_until = Some(now + WAKE_BOUND);
            self.fresh = Fresh::Waiting { since: now };
            self.settled = false;
            self.began = true;
            return true;
        };
        let waiting = matches!(self.fresh, Fresh::Waiting { .. });
        if (waiting || !self.settled) && now < until {
            return true;
        }
        if waiting {
            info!(
                bound_ms = WAKE_BOUND.as_millis(),
                "the orientation sensor did not answer before the wake"
            );
        }
        self.release();
        false
    }

    /// No wake waits: the next one starts its own.
    fn release(&mut self) {
        self.held_until = None;
        if matches!(self.fresh, Fresh::Waiting { .. }) {
            self.fresh = Fresh::None;
        }
    }

    /// Whether a hold began since the last call: the sensors are claimed on
    /// the next turn of the loop, which must come before the hold's end.
    pub(super) fn take_began(&mut self) -> bool {
        std::mem::take(&mut self.began)
    }

    /// The orientation sensor runs for a held wake as for a lit panel.
    pub(super) fn wants_orientation(&self) -> bool {
        self.held_until.is_some()
    }

    /// The accelerometer runs only until its first vector.
    pub(super) fn wants_gravity(&self) -> bool {
        matches!(self.fresh, Fresh::Waiting { .. })
    }

    pub(super) fn note_settled(&mut self, settled: bool) {
        self.settled = settled;
    }

    /// Passes on an orientation the sensor service reported, unless it only
    /// repeats, late, the edge from before the wake while the first vector's
    /// edge awaits steinerd's verdict.
    pub(super) fn note_orientation(&mut self, orientation: Orientation) -> Option<Orientation> {
        if orientation == Orientation::Undefined {
            return Some(orientation);
        }
        let previous = self.reported.replace(orientation);
        if let Fresh::Confirming { .. } = self.fresh {
            if previous == Some(orientation) {
                return None;
            }
            self.fresh = Fresh::None;
        }
        Some(orientation)
    }

    /// Takes the first vector of a wake: the edge it shows, when that is not
    /// the edge the sensor service reports.
    pub(super) fn note_gravity(&mut self, gravity: Gravity, now: Instant) -> Option<Orientation> {
        let Fresh::Waiting { since } = self.fresh else {
            return None;
        };
        self.fresh = Fresh::None;
        let current = self.reported.unwrap_or(Orientation::Undefined);
        let estimate = gravity.0.and_then(|vector| edge_up(vector, current));
        info!(
            ?estimate,
            reported = ?self.reported,
            elapsed_ms = now.saturating_duration_since(since).as_millis(),
            "read a fresh orientation before the wake"
        );
        let estimate = estimate.filter(|&edge| Some(edge) != self.reported)?;
        self.fresh = Fresh::Confirming {
            estimate,
            until: now + CONFIRM_BOUND,
        };
        Some(estimate)
    }

    /// When steinerd did not report the first vector's edge in time, the
    /// edge it reports.
    pub(super) fn expire(&mut self, now: Instant) -> Option<Orientation> {
        let Fresh::Confirming { estimate, until } = self.fresh else {
            return None;
        };
        if now < until {
            return None;
        }
        self.fresh = Fresh::None;
        let reported = self.reported.filter(|&edge| edge != estimate)?;
        info!(
            ?estimate,
            ?reported,
            "the orientation sensor kept its edge after the wake; returning to it"
        );
        Some(reported)
    }

    pub(super) fn limit_dispatch_timeout(&self, now: Instant, timeout: Duration) -> Duration {
        let confirm = match self.fresh {
            Fresh::Confirming { until, .. } => Some(until),
            _ => None,
        };
        [self.held_until, confirm]
            .into_iter()
            .flatten()
            .fold(timeout, |timeout, deadline| {
                timeout.min(deadline.saturating_duration_since(now))
            })
    }
}

/// Takes out of the queued power requests the wakes that wait for a fresh
/// orientation. Queue them again after the power requests are applied, so
/// that they stay the effective power state.
pub(super) fn take_held_wakes(
    scanouts: &[Scanout],
    events: &mut RuntimeState,
    now: Instant,
) -> BTreeMap<OutputId, bool> {
    let follows = orientation_sensor::follows_sensor(
        events.frontend().settings.locked_sensor_rotation(),
        events.lock_screen_rotation(),
    );
    let wakes = scanouts
        .iter()
        .filter(|scanout| {
            let output = scanout.output.id;
            !scanout.powered
                && events.output_power_requests.get(&output) == Some(&true)
                && output_topology::orientation_sensor_output(&scanout.output.name)
                && !events.ambient_display.refreshing(output)
                && !events.fingerprint.exclusive_for(output)
        })
        .map(|scanout| scanout.output.id)
        .collect::<Vec<_>>();
    if wakes.is_empty() {
        events.wake_orientation.release();
        return BTreeMap::new();
    }
    if !events.wake_orientation.hold(follows, now) {
        return BTreeMap::new();
    }
    wakes
        .into_iter()
        .filter_map(|output| {
            events
                .output_power_requests
                .remove(&output)
                .map(|powered| (output, powered))
        })
        .collect()
}

#[cfg(test)]
#[path = "wake_orientation/tests.rs"]
mod tests;

//! Which way up the device is held, from steinerd or iio-sensor-proxy.

use denial_core::topology::OutputTransform;

use super::system_sensor::{ProxySensor, Reading};

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum Orientation {
    Undefined,
    Normal,
    BottomUp,
    LeftUp,
    RightUp,
}

impl Orientation {
    pub(super) const fn output_rotation(self) -> OutputTransform {
        match self {
            Self::Undefined | Self::Normal => OutputTransform::Normal,
            Self::BottomUp => OutputTransform::Rotate180,
            // steinerd names the physical edge which points upward.
            // The desktop must turn in the opposite direction to remain
            // upright in panel coordinates.
            Self::LeftUp => OutputTransform::Rotate90,
            Self::RightUp => OutputTransform::Rotate270,
        }
    }

    /// Service loss and unknown readings are not an instruction to return to
    /// natural orientation. Keep the last valid reading for later unlocking.
    pub(super) fn update_rotation(self, latest: &mut OutputTransform) {
        if self != Self::Undefined {
            *latest = self.output_rotation();
        }
    }

    /// Coalescing must not let a service-loss marker erase a valid reading
    /// already queued during the same calloop dispatch.
    pub(super) fn update_pending(self, pending: &mut Option<Self>) {
        if self != Self::Undefined {
            *pending = Some(self);
        }
    }

    fn parse(value: &str) -> Self {
        match value {
            "normal" => Self::Normal,
            "bottom-up" => Self::BottomUp,
            "left-up" => Self::LeftUp,
            "right-up" => Self::RightUp,
            _ => Self::Undefined,
        }
    }
}

/// What the locked session shows, as `lockScreen.portrait` says.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum LockScreenRotation {
    /// The lock screen is shown, upright in portrait.
    Portrait,
    /// The session is unlocked, or its lock screen turns with the device.
    Free,
}

impl LockScreenRotation {
    /// Portrait only while the session is locked and the user opted in.
    pub(super) fn of(session_locked: bool, portrait_setting: bool) -> Self {
        if session_locked && portrait_setting {
            Self::Portrait
        } else {
            Self::Free
        }
    }
}

/// Select policy independently of renderer readiness: deferred applications
/// still retain the latest observation, while a lock retains the applied one.
/// A portrait lock screen comes before both and leaves them as they were, so
/// unlocking returns to the latest observation or the rotation lock.
pub(super) fn select_rotation(
    latest: OutputTransform,
    locked: Option<OutputTransform>,
    lock_screen: LockScreenRotation,
) -> OutputTransform {
    match lock_screen {
        LockScreenRotation::Portrait => OutputTransform::Normal,
        LockScreenRotation::Free => locked.unwrap_or(latest),
    }
}

/// Whether the sensor decides the rotation: neither a rotation lock nor a
/// portrait lock screen does.
pub(super) fn follows_sensor(
    locked: Option<OutputTransform>,
    lock_screen: LockScreenRotation,
) -> bool {
    locked.is_none() && lock_screen == LockScreenRotation::Free
}

impl Reading for Orientation {
    const SENSOR: &'static str = "orientation";
    const PRESENT: &'static str = "HasOrientation";
    const PROPERTY: &'static str = "Orientation";
    // Names the edge which points upward in the same words.
    const PROXY: Option<ProxySensor> = Some(ProxySensor {
        claim: "ClaimAccelerometer",
        release: "ReleaseAccelerometer",
        present: "HasAccelerometer",
        property: "AccelerometerOrientation",
        requires: None,
    });
    const NONE: Self = Self::Undefined;

    type Value = String;

    fn read(value: String) -> Self {
        Self::parse(&value)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rotation_lock_coalescing_keeps_valid_reading_before_service_loss() {
        let mut pending = None;
        Orientation::Undefined.update_pending(&mut pending);
        assert_eq!(pending, None);
        Orientation::LeftUp.update_pending(&mut pending);
        Orientation::RightUp.update_pending(&mut pending);
        Orientation::Undefined.update_pending(&mut pending);
        assert_eq!(pending, Some(Orientation::RightUp));
    }

    #[test]
    fn rotation_lock_keeps_latest_valid_reading_for_unlock() {
        let free = LockScreenRotation::Free;
        let frozen = OutputTransform::Rotate90;
        let mut latest = frozen;
        Orientation::BottomUp.update_rotation(&mut latest);
        assert_eq!(select_rotation(latest, Some(frozen), free), frozen);
        Orientation::RightUp.update_rotation(&mut latest);
        Orientation::Undefined.update_rotation(&mut latest);
        assert_eq!(select_rotation(latest, Some(frozen), free), frozen);
        assert_eq!(
            select_rotation(latest, None, free),
            OutputTransform::Rotate270
        );
        Orientation::Normal.update_rotation(&mut latest);
        assert_eq!(select_rotation(latest, None, free), OutputTransform::Normal);
    }

    #[test]
    fn only_an_unlocked_rotation_follows_the_sensor() {
        let free = LockScreenRotation::Free;
        assert!(follows_sensor(None, free));
        assert!(!follows_sensor(Some(OutputTransform::Normal), free));
        assert!(!follows_sensor(None, LockScreenRotation::Portrait));
    }

    #[test]
    fn portrait_lock_screen_wins_and_unlocking_returns_to_the_device() {
        let portrait = LockScreenRotation::Portrait;
        let mut latest = OutputTransform::Normal;
        Orientation::LeftUp.update_rotation(&mut latest);
        // Locked: upright, over both the sensor and a rotation lock.
        assert_eq!(
            select_rotation(latest, None, portrait),
            OutputTransform::Normal
        );
        assert_eq!(
            select_rotation(latest, Some(OutputTransform::Rotate180), portrait),
            OutputTransform::Normal
        );
        // Readings while locked are kept for the unlock.
        Orientation::RightUp.update_rotation(&mut latest);
        let free = LockScreenRotation::Free;
        assert_eq!(
            select_rotation(latest, None, free),
            OutputTransform::Rotate270
        );
        assert_eq!(
            select_rotation(latest, Some(OutputTransform::Rotate180), free),
            OutputTransform::Rotate180
        );
    }

    #[test]
    fn a_locked_session_turns_with_the_device_unless_the_user_opted_in() {
        // Off, the default: the lock screen follows the sensor.
        assert_eq!(
            LockScreenRotation::of(true, false),
            LockScreenRotation::Free
        );
        assert_eq!(
            LockScreenRotation::of(true, true),
            LockScreenRotation::Portrait
        );
        // Unlocked, the setting does nothing.
        assert_eq!(
            LockScreenRotation::of(false, true),
            LockScreenRotation::Free
        );
        let mut latest = OutputTransform::Normal;
        Orientation::LeftUp.update_rotation(&mut latest);
        assert_eq!(
            select_rotation(latest, None, LockScreenRotation::of(true, false)),
            OutputTransform::Rotate90
        );
    }

    #[test]
    fn physical_edge_orientation_uses_wayland_rotation_direction() {
        assert_eq!(
            Orientation::LeftUp.output_rotation(),
            OutputTransform::Rotate90
        );
        assert_eq!(
            Orientation::RightUp.output_rotation(),
            OutputTransform::Rotate270
        );
    }
}

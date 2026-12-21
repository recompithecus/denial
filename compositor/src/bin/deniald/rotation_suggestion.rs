//! The rotate button's end in deniald. While rotation is locked and the
//! device is held another way, the shell is told which way that is, and it
//! may ask the lock to hold that way instead. The lock stays on.
//!
//! Both directions use one channel. Rotations are quarter turns of the
//! output transform, as `rotationLock.orientation / 90`.
//!
//! - deniald to the shell, on every change: `[offered, held]`. `held` is
//!   the rotation the lock holds (0 while unlocked); `offered` is the way
//!   the device is held now, or [`NOTHING`] when there is nothing to offer.
//! - the shell to deniald: `[offered]`, the way its button offered. deniald
//!   holds it only while it is still the way the device is held.

use std::ffi::CStr;

use denial_core::topology::OutputTransform;

pub(super) const CHANNEL: &CStr = c"denial/rotation_suggestion";

/// No offer: unlocked, held the way the lock holds, or no lit panel turns
/// with the sensor.
pub(super) const NOTHING: u8 = 0xff;

/// What the shell is told.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct Suggestion {
    pub(super) held: OutputTransform,
    pub(super) offered: Option<OutputTransform>,
}

impl Suggestion {
    /// `latest`: the last valid sensor reading, kept while locked.
    /// `locked`: the rotation the lock holds, `None` while unlocked.
    /// `follows_sensor`: a lit panel turns with the sensor. A desk monitor
    /// does not, so it gets no offer.
    pub(super) fn of(
        latest: OutputTransform,
        locked: Option<OutputTransform>,
        follows_sensor: bool,
    ) -> Self {
        let held = locked.map_or(OutputTransform::Normal, quarter_turn);
        let latest = quarter_turn(latest);
        let offered = (locked.is_some() && follows_sensor && latest != held).then_some(latest);
        Self { held, offered }
    }

    pub(super) fn packet(self) -> [u8; 2] {
        [self.offered.map_or(NOTHING, quarters), quarters(self.held)]
    }

    /// The rotation to hold for the shell's `request`, when the request is
    /// still what this suggestion offers.
    pub(super) fn accepts(self, request: OutputTransform) -> Option<OutputTransform> {
        self.offered
            .filter(|offered| *offered == quarter_turn(request))
    }
}

/// The rotation in the shell's hold request, if the packet is one.
pub(super) fn decode_hold(packet: &[u8]) -> Option<OutputTransform> {
    match packet {
        [turns] => from_quarters(*turns),
        _ => None,
    }
}

/// Only the four plain rotations; a flipped transform counts as upright, as
/// the settings document does.
fn quarter_turn(rotation: OutputTransform) -> OutputTransform {
    match rotation {
        OutputTransform::Rotate90 => OutputTransform::Rotate90,
        OutputTransform::Rotate180 => OutputTransform::Rotate180,
        OutputTransform::Rotate270 => OutputTransform::Rotate270,
        _ => OutputTransform::Normal,
    }
}

fn quarters(rotation: OutputTransform) -> u8 {
    match quarter_turn(rotation) {
        OutputTransform::Rotate90 => 1,
        OutputTransform::Rotate180 => 2,
        OutputTransform::Rotate270 => 3,
        _ => 0,
    }
}

fn from_quarters(turns: u8) -> Option<OutputTransform> {
    match turns {
        0 => Some(OutputTransform::Normal),
        1 => Some(OutputTransform::Rotate90),
        2 => Some(OutputTransform::Rotate180),
        3 => Some(OutputTransform::Rotate270),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const UP: OutputTransform = OutputTransform::Normal;
    const LEFT: OutputTransform = OutputTransform::Rotate90;
    const DOWN: OutputTransform = OutputTransform::Rotate180;
    const RIGHT: OutputTransform = OutputTransform::Rotate270;

    #[test]
    fn a_lock_held_another_way_offers_the_way_the_device_is_held() {
        let suggestion = Suggestion::of(LEFT, Some(UP), true);
        assert_eq!(suggestion.offered, Some(LEFT));
        assert_eq!(suggestion.packet(), [1, 0]);
        assert_eq!(Suggestion::of(DOWN, Some(RIGHT), true).packet(), [2, 3]);
    }

    #[test]
    fn nothing_is_offered_unlocked_held_the_locked_way_or_on_a_desk() {
        // Unlocked, the screen turns by itself.
        assert_eq!(Suggestion::of(LEFT, None, true).packet(), [NOTHING, 0]);
        // Held the way the lock holds.
        assert_eq!(
            Suggestion::of(LEFT, Some(LEFT), true).packet(),
            [NOTHING, 1]
        );
        // No lit panel turns with the sensor.
        assert_eq!(Suggestion::of(LEFT, Some(UP), false).packet(), [NOTHING, 0]);
    }

    #[test]
    fn a_flipped_transform_counts_as_its_plain_rotation() {
        let suggestion = Suggestion::of(OutputTransform::Flipped, Some(LEFT), true);
        assert_eq!(suggestion.packet(), [0, 1]);
    }

    #[test]
    fn a_hold_is_accepted_only_for_the_way_still_offered() {
        let suggestion = Suggestion::of(RIGHT, Some(UP), true);
        assert_eq!(suggestion.accepts(RIGHT), Some(RIGHT));
        // The device turned again before the tap reached deniald.
        assert_eq!(suggestion.accepts(LEFT), None);
        // Nothing offered, nothing held.
        assert_eq!(Suggestion::of(RIGHT, None, true).accepts(RIGHT), None);
        assert_eq!(Suggestion::of(UP, Some(UP), true).accepts(UP), None);
    }

    #[test]
    fn hold_requests_carry_one_quarter_count() {
        assert_eq!(decode_hold(&[0]), Some(UP));
        assert_eq!(decode_hold(&[3]), Some(RIGHT));
        assert_eq!(decode_hold(&[4]), None);
        assert_eq!(decode_hold(&[NOTHING]), None);
        assert_eq!(decode_hold(&[]), None);
        assert_eq!(decode_hold(&[1, 0]), None);
    }
}

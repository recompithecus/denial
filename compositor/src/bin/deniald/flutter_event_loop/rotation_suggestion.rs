//! The rotate button in the event loop: a hold the shell asked for moves the
//! lock before the sensor orientation is applied, so the screen turns in the
//! same pass; then the shell learns what it may offer now.

use super::*;
use crate::rotation_suggestion::Suggestion;

impl Session<'_, '_> {
    pub(super) fn synchronize_rotation_suggestion(&mut self) -> Result<(), Box<dyn Error>> {
        let follows_sensor = self.scanouts.iter().any(|scanout| {
            scanout.powered && output_topology::orientation_sensor_output(&scanout.output.name)
        });
        let suggestion = |events: &RuntimeState, latest| {
            Suggestion::of(
                latest,
                events.frontend().settings.locked_sensor_rotation(),
                follows_sensor,
            )
        };
        let latest = self.pending_sensor_rotation;
        if let Some(request) = self.flutter.take_rotation_hold() {
            match suggestion(&self.events, latest).accepts(request) {
                Some(rotation) => self.hold_rotation(rotation),
                None => debug!(
                    ?request,
                    ?latest,
                    "ignored a rotation hold that is no longer offered"
                ),
            }
        }
        let packet = suggestion(&self.events, latest).packet();
        self.flutter.publish_rotation_suggestion(packet)
    }

    /// Moves the lock's hold; the lock stays on.
    fn hold_rotation(&mut self, rotation: OutputTransform) {
        let settings = &mut self.events.frontend_mut().settings;
        match settings
            .prepare_rotation_hold(rotation)
            .and_then(|prepared| settings.commit(prepared))
        {
            Ok(()) => info!(
                ?rotation,
                "rotation lock now holds the way the device is held"
            ),
            Err(error) => warn!(%error, "could not move the rotation lock's hold"),
        }
    }
}

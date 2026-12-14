//! `display.rotationAnimation`: how an output turns to a new rotation.

use serde_json::Value;

use super::SettingsManager;
use crate::flutter_runtime::RotationAnimation;

impl SettingsManager {
    /// `turn` (the default), `crossfade` or `fade`; Settings writes it, and
    /// the next rotation reads it.
    pub(crate) fn rotation_animation(&self) -> RotationAnimation {
        RotationAnimation::from_setting(
            self.document
                .get("display")
                .and_then(|display| display.get("rotationAnimation"))
                .and_then(Value::as_str),
        )
    }
}

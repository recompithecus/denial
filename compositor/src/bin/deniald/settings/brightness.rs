use serde_json::Value;

use super::SettingsManager;

impl SettingsManager {
    /// Whether the built-in panel's brightness follows the light around it.
    pub(crate) fn automatic_brightness(&self) -> bool {
        self.document
            .get("display")
            .and_then(|display| display.get("automaticBrightness"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
    }
}

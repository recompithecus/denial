//! `appearance.extraDim`: the shell's brightness slider goes on below the
//! backlight into software dimming, and deniald lifts that dimming when the
//! screen turns on in bright light (`extra_dim.rs`).

use serde_json::Value;

use super::SettingsManager;

impl SettingsManager {
    /// Off by default, and while the key is missing or not a bool.
    pub(crate) fn extra_dim(&self) -> bool {
        self.document
            .get("appearance")
            .and_then(|appearance| appearance.get("extraDim"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
    }
}

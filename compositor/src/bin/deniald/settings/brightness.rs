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

    /// `appearance.extraDim` lets a bright wake clear software dimming.
    pub(crate) fn extra_dim(&self) -> bool {
        extra_dim(self.document.get("appearance"))
    }
}

fn extra_dim(appearance: Option<&Value>) -> bool {
    appearance
        .and_then(|appearance| appearance.get("extraDim"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn extra_dim_requires_an_explicit_boolean() {
        for (appearance, on) in [
            (json!({}), false),
            (json!({"extraDim": "on"}), false),
            (json!({"extraDim": false}), false),
            (json!({"extraDim": true}), true),
        ] {
            assert_eq!(extra_dim(Some(&appearance)), on);
        }
    }
}

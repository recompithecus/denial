//! The rotation lock's part of the settings document: whether it is on, and
//! the device rotation it holds.

use denial_core::topology::OutputTransform;
use serde_json::{Map, Value};

use super::{SettingsError, SettingsManager};

impl SettingsManager {
    pub(super) fn capture_rotation_lock(
        &self,
        document: &mut Map<String, Value>,
    ) -> Result<Option<OutputTransform>, SettingsError> {
        let enabled = rotation_lock_enabled(document)?;
        let rotation = if enabled {
            match self
                .locked_sensor_rotation()
                .unwrap_or(self.current_sensor_rotation)
            {
                OutputTransform::Rotate90 => OutputTransform::Rotate90,
                OutputTransform::Rotate180 => OutputTransform::Rotate180,
                OutputTransform::Rotate270 => OutputTransform::Rotate270,
                _ => OutputTransform::Normal,
            }
        } else {
            OutputTransform::Normal
        };
        document.insert(
            "rotationLock".to_owned(),
            serde_json::json!({
                "enabled": enabled,
                "orientation": rotation_degrees(rotation),
            }),
        );

        Ok(enabled.then_some(rotation))
    }
}

/// Rotation stays locked until the user turns automatic rotation on.
pub(super) fn rotation_lock_enabled(document: &Map<String, Value>) -> Result<bool, SettingsError> {
    let Some(value) = document.get("rotationLock") else {
        return Ok(true);
    };
    let value = value
        .as_object()
        .ok_or_else(|| SettingsError::Document("rotationLock must be an object".to_owned()))?;
    match value.get("enabled") {
        None => Ok(true),
        Some(Value::Bool(enabled)) => Ok(*enabled),
        _ => Err(SettingsError::Document(
            "rotationLock.enabled must be a boolean".to_owned(),
        )),
    }
}

fn rotation_degrees(rotation: OutputTransform) -> u16 {
    match rotation {
        OutputTransform::Rotate90 => 90,
        OutputTransform::Rotate180 => 180,
        OutputTransform::Rotate270 => 270,
        _ => 0,
    }
}

pub(super) fn parse_rotation_lock(
    document: &Map<String, Value>,
) -> Result<Option<OutputTransform>, SettingsError> {
    let enabled = rotation_lock_enabled(document)?;
    let degrees = document
        .get("rotationLock")
        .and_then(|value| value.get("orientation"));
    let rotation = match degrees {
        None => OutputTransform::Normal,
        Some(value) => match value.as_u64() {
            Some(0) => OutputTransform::Normal,
            Some(90) => OutputTransform::Rotate90,
            Some(180) => OutputTransform::Rotate180,
            Some(270) => OutputTransform::Rotate270,
            _ => {
                return Err(SettingsError::Document(
                    "rotationLock.orientation must be 0, 90, 180 or 270".to_owned(),
                ));
            }
        },
    };
    Ok(enabled.then_some(rotation))
}

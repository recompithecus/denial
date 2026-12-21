//! The rotation lock's part of the settings document: whether it is on, and
//! the device rotation it holds.

use denial_core::topology::OutputTransform;
use serde_json::{Map, Value};

use super::{PreparedSettingsUpdate, SettingsError, SettingsManager, TypedSettings};

impl SettingsManager {
    /// Keeps the lock on and moves its hold to `rotation`: the rotate
    /// button's request. The shell may not name a rotation in the document
    /// (see `capture_rotation_lock`); this is the one native path that does,
    /// for a rotation the sensor reported.
    pub(crate) fn prepare_rotation_hold(
        &self,
        rotation: OutputTransform,
    ) -> Result<PreparedSettingsUpdate, SettingsError> {
        let rotation = plain_rotation(rotation);
        let mut document = self.document.clone();
        document.insert("revision".to_owned(), Value::from(self.next_revision()?));
        document.insert(
            "rotationLock".to_owned(),
            serde_json::json!({
                "enabled": true,
                "orientation": rotation_degrees(rotation),
            }),
        );
        self.prepare(
            document,
            TypedSettings {
                locked_sensor_rotation: Some(rotation),
                ..self.typed.clone()
            },
        )
    }

    pub(super) fn capture_rotation_lock(
        &self,
        document: &mut Map<String, Value>,
    ) -> Result<Option<OutputTransform>, SettingsError> {
        let enabled = rotation_lock_enabled(document)?;
        let rotation = if enabled {
            plain_rotation(
                self.locked_sensor_rotation()
                    .unwrap_or(self.current_sensor_rotation),
            )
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

/// One of the four rotations a lock can hold; a flipped transform holds
/// upright.
fn plain_rotation(rotation: OutputTransform) -> OutputTransform {
    match rotation {
        OutputTransform::Rotate90 => OutputTransform::Rotate90,
        OutputTransform::Rotate180 => OutputTransform::Rotate180,
        OutputTransform::Rotate270 => OutputTransform::Rotate270,
        _ => OutputTransform::Normal,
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

#[cfg(test)]
mod tests {
    use std::sync::atomic::Ordering;

    use super::super::SETTINGS_TEMP_SEQUENCE;
    use super::*;

    #[test]
    fn a_hold_keeps_the_lock_on_and_survives_restart() {
        let sequence = SETTINGS_TEMP_SEQUENCE.fetch_add(1, Ordering::Relaxed);
        let directory = std::env::temp_dir().join(format!(
            "denial-rotation-hold-{}-{sequence}",
            std::process::id()
        ));
        std::fs::create_dir_all(&directory).unwrap();
        let path = directory.join("denial/settings.json");
        let mut manager = SettingsManager::load_path(path.clone()).unwrap();
        assert_eq!(
            manager.locked_sensor_rotation(),
            Some(OutputTransform::Normal)
        );
        let revision = manager.revision();
        let prepared = manager
            .prepare_rotation_hold(OutputTransform::Rotate270)
            .unwrap();
        manager.commit(prepared).unwrap();
        assert!(manager.revision() > revision);
        assert_eq!(
            manager.locked_sensor_rotation(),
            Some(OutputTransform::Rotate270)
        );
        let published: Value = serde_json::from_str(&manager.document_json().unwrap()).unwrap();
        assert_eq!(
            published["rotationLock"],
            serde_json::json!({"enabled": true, "orientation": 270})
        );
        // A shell write that leaves the lock as it is keeps the new hold.
        let prepared = manager
            .prepare_shell_update(manager.revision(), &published.to_string())
            .unwrap();
        manager.commit(prepared).unwrap();
        assert_eq!(
            manager.locked_sensor_rotation(),
            Some(OutputTransform::Rotate270)
        );
        assert_eq!(
            SettingsManager::load_path(path)
                .unwrap()
                .locked_sensor_rotation(),
            Some(OutputTransform::Rotate270)
        );
        // A flipped reading holds upright, as the document allows no other.
        let prepared = manager
            .prepare_rotation_hold(OutputTransform::Flipped90)
            .unwrap();
        manager.commit(prepared).unwrap();
        assert_eq!(
            manager.locked_sensor_rotation(),
            Some(OutputTransform::Normal)
        );
        let _ = std::fs::remove_dir_all(directory);
    }
}

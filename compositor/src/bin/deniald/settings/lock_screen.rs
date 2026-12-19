//! `lockScreen.portrait`: the locked phone shows its lock screen upright in
//! portrait, whichever way the device is held, as phones do. Automatic
//! orientation and rotation lock apply again once the session unlocks.
//!
//! On by default on a phone, off on a desk: a tablet or laptop held in
//! landscape keeps its lock screen in landscape.

use serde_json::{Map, Value};

use super::SettingsManager;

impl SettingsManager {
    /// Whether the lock screen stays portrait while the session is locked.
    pub(crate) fn lock_screen_portrait(&self) -> bool {
        lock_screen_portrait(&self.document)
    }
}

fn lock_screen_portrait(document: &Map<String, Value>) -> bool {
    document
        .get("lockScreen")
        .and_then(Value::as_object)
        .and_then(|lock| lock.get("portrait"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
}

/// A phone's lock screen stays portrait.
pub(super) fn seed_mobile_lock_screen(document: &mut Map<String, Value>) {
    document.insert(
        "lockScreen".to_owned(),
        serde_json::json!({"portrait": true}),
    );
}

#[cfg(test)]
mod tests {
    use super::super::default_document;
    use super::*;

    #[test]
    fn a_phone_keeps_its_lock_screen_portrait_and_a_desk_does_not() {
        let (phone, _, _) = default_document(true);
        assert!(lock_screen_portrait(&phone));
        let (desk, _, _) = default_document(false);
        assert!(!lock_screen_portrait(&desk));
    }

    #[test]
    fn the_document_turns_the_portrait_lock_screen_on_and_off() {
        let document = |value: Value| value.as_object().cloned().unwrap();
        assert!(!lock_screen_portrait(&document(serde_json::json!({}))));
        assert!(!lock_screen_portrait(&document(
            serde_json::json!({"lockScreen": {"portrait": false}})
        )));
        assert!(lock_screen_portrait(&document(
            serde_json::json!({"lockScreen": {"portrait": true, "callsApp": "x"}})
        )));
        // A value of the wrong type is not an instruction.
        assert!(!lock_screen_portrait(&document(
            serde_json::json!({"lockScreen": {"portrait": "yes"}})
        )));
    }
}

//! `lockScreen.portrait`: an opt-in setting to always show the lock screen
//! in portrait, as Android does, whichever way the device is held.
//! Automatic orientation and rotation lock apply again once the session
//! unlocks.
//!
//! Off by default on every profile: the lock screen turns with the device,
//! or stays as the rotation lock holds it, until the user turns this on.
//!
//! `lockScreen.keyringAfterRestart`: at the first unlock with the PIN after a
//! restart, Denial asks for the keyring password too (`keyring_step`). On
//! unless the user turned it off.

use serde_json::{Map, Value};

use super::SettingsManager;

impl SettingsManager {
    /// Whether the lock screen stays portrait while the session is locked.
    pub(crate) fn lock_screen_portrait(&self) -> bool {
        lock_screen_portrait(&self.document)
    }

    /// Whether the first PIN unlock since a restart asks for the keyring
    /// password too.
    pub(crate) fn keyring_after_restart(&self) -> bool {
        keyring_after_restart(&self.document)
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

fn keyring_after_restart(document: &Map<String, Value>) -> bool {
    document
        .get("lockScreen")
        .and_then(Value::as_object)
        .and_then(|lock| lock.get("keyringAfterRestart"))
        .and_then(Value::as_bool)
        .unwrap_or(true)
}

#[cfg(test)]
mod tests {
    use super::super::default_document;
    use super::*;

    #[test]
    fn the_portrait_lock_screen_is_off_by_default_on_every_profile() {
        for mobile in [true, false] {
            let (document, _, _) = default_document(mobile);
            assert!(!lock_screen_portrait(&document), "mobile: {mobile}");
            // The default document leaves the setting unset: opt-in only.
            let lock = document.get("lockScreen").and_then(Value::as_object);
            assert!(lock.is_none_or(|lock| !lock.contains_key("portrait")));
        }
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

    #[test]
    fn the_keyring_is_asked_for_after_a_restart_unless_turned_off() {
        let document = |value: Value| value.as_object().cloned().unwrap();
        for mobile in [true, false] {
            let (defaults, _, _) = default_document(mobile);
            assert!(keyring_after_restart(&defaults), "mobile: {mobile}");
        }
        assert!(keyring_after_restart(&document(serde_json::json!({}))));
        assert!(!keyring_after_restart(&document(
            serde_json::json!({"lockScreen": {"keyringAfterRestart": false}})
        )));
        assert!(keyring_after_restart(&document(
            serde_json::json!({"lockScreen": {"keyringAfterRestart": "no"}})
        )));
    }
}

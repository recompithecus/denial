use super::super::{
    MouseSettings, OutputTransform, SETTINGS_SCHEMA_VERSION, SETTINGS_TEMP_SEQUENCE, SettingsError,
    SettingsManager,
};
use super::*;
use std::sync::atomic::Ordering;

/// A user document and a defaults file in a temporary folder.
struct Layers(PathBuf);

impl Layers {
    fn new(label: &str, defaults: Value) -> Self {
        let sequence = SETTINGS_TEMP_SEQUENCE.fetch_add(1, Ordering::Relaxed);
        let root = std::env::temp_dir().join(format!(
            "denial-defaults-{label}-{}-{sequence}",
            std::process::id()
        ));
        fs::create_dir_all(root.join("home/denial")).unwrap();
        fs::create_dir_all(root.join("system/denial")).unwrap();
        let layers = Self(root);
        layers.write_defaults(&defaults);
        layers
    }

    fn user_path(&self) -> PathBuf {
        self.0.join("home/denial/settings.json")
    }

    fn defaults_path(&self) -> PathBuf {
        self.0.join("system/denial/settings.json")
    }

    fn write_defaults(&self, defaults: &Value) {
        fs::write(self.defaults_path(), defaults.to_string()).unwrap();
    }

    fn write_user(&self, user: &Value) {
        fs::write(self.user_path(), user.to_string()).unwrap();
    }

    fn user(&self) -> Value {
        serde_json::from_slice(&fs::read(self.user_path()).unwrap()).unwrap()
    }

    fn load(&self) -> SettingsManager {
        SettingsManager::load_layered(self.user_path(), SettingsDefaults::at(self.defaults_path()))
            .unwrap()
    }
}

impl Drop for Layers {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

fn effective(manager: &SettingsManager) -> Value {
    serde_json::from_str(&manager.document_json().unwrap()).unwrap()
}

/// What the shell sends: the whole effective document, with `change` made.
fn shell_save(manager: &mut SettingsManager, change: impl FnOnce(&mut Value)) {
    let mut document = effective(manager);
    change(&mut document);
    let prepared = manager
        .prepare_shell_update(manager.revision(), &document.to_string())
        .unwrap();
    manager.commit(prepared).unwrap();
}

fn reload(manager: &mut SettingsManager) {
    let prepared = manager
        .prepare_external_reload()
        .unwrap()
        .expect("the change should produce a transaction");
    manager.commit(prepared).unwrap();
}

fn user_keys(user: &Value) -> Vec<&str> {
    user.as_object()
        .unwrap()
        .keys()
        .map(String::as_str)
        .collect()
}

#[test]
fn user_document_layers_over_the_defaults_and_validates_merged() {
    let layers = Layers::new(
        "merge",
        serde_json::json!({
            "appearance": {"transparencyMode": "off", "cursorSize": 40},
            "keyboard": {"layouts": [{"layout": "us"}, {"layout": "de"}]},
            "osk": {"predictionLanguages": ["en", "de"]},
            "revision": 77,
        }),
    );
    layers.write_user(&serde_json::json!({
        "version": SETTINGS_SCHEMA_VERSION,
        "appearance": {"cursorSize": 48},
        "keyboard": {"repeatRateHz": 40},
        "osk": {"predictionLanguages": ["fr"]},
    }));
    let manager = layers.load();
    let document = effective(&manager);

    // Objects merge key by key; arrays and scalars replace.
    assert_eq!(document["appearance"]["transparencyMode"], "off");
    assert_eq!(manager.cursor_size(), 48);
    assert_eq!(manager.keyboard().layouts.len(), 2);
    assert_eq!(manager.keyboard().repeat_rate_hz, 40);
    assert_eq!(manager.prediction_languages(), ["fr"]);
    // A defaults file cannot set the session's revision.
    assert_eq!(manager.revision(), 1);

    // The merged document is what is validated: a partial keyboard is valid
    // only beside the defaults' layouts, and a bad value is still rejected.
    layers.write_user(&serde_json::json!({"keyboard": {"repeatRateHz": 1000}}));
    assert!(
        SettingsDefaults::at(layers.defaults_path())
            .parse_user(&fs::read(layers.user_path()).unwrap())
            .is_err()
    );
    assert!(parse_document(br#"{"version":30,"keyboard":{"repeatRateHz":40}}"#).is_err());
}

#[test]
fn writes_only_values_that_differ_from_the_defaults() {
    let layers = Layers::new(
        "diff",
        serde_json::json!({
            "appearance": {"transparencyMode": "off", "panelOpacity": 1},
            "power": {"idleDpmsTimeoutSeconds": 30},
        }),
    );
    layers.write_user(&serde_json::json!({}));
    let mut manager = layers.load();
    let user = layers.user();
    assert_eq!(user["revision"], 1);
    assert_eq!(user["version"], SETTINGS_SCHEMA_VERSION);
    assert!(user.get("power").is_none());
    assert!(user.get("keyboard").is_none());

    // The shell sends every key; only the change is kept. `1.0` equals the
    // defaults' `1`.
    shell_save(&mut manager, |document| {
        document["appearance"]["panelOpacity"] = Value::from(1.0);
        document["power"]["idleDpmsTimeoutSeconds"] = Value::from(60);
    });
    let user = layers.user();
    assert_eq!(user_keys(&user), ["power", "revision", "version"]);
    assert_eq!(
        user["power"],
        serde_json::json!({"idleDpmsTimeoutSeconds": 60})
    );

    // Setting it back to the default drops it: the key follows the system again.
    shell_save(&mut manager, |document| {
        document["power"]["idleDpmsTimeoutSeconds"] = Value::from(30);
    });
    assert_eq!(user_keys(&layers.user()), ["revision", "version"]);

    // Native-owned sections are written the same way.
    let update = manager
        .prepare_mouse_update(
            manager.revision(),
            MouseSettings {
                speed: 0.5,
                ..MouseSettings::default()
            },
        )
        .unwrap();
    manager.commit(update).unwrap();
    assert_eq!(layers.user()["mouse"], serde_json::json!({"speed": 0.5}));
}

#[test]
fn defaults_and_user_edits_reload_live() {
    let layers = Layers::new("reload", serde_json::json!({"apps": {"scale": 1.25}}));
    layers.write_user(&serde_json::json!({"power": {"idleDpmsTimeoutSeconds": 90}}));
    let mut manager = layers.load();
    let revision = manager.revision();
    assert!(manager.prepare_external_reload().unwrap().is_none());

    layers.write_defaults(&serde_json::json!({
        "apps": {"scale": 2.0},
        "power": {"idleDpmsTimeoutSeconds": 30},
    }));
    reload(&mut manager);
    assert_eq!(manager.revision(), revision + 1);
    assert_eq!(manager.apps_scale(), 2.0);
    // The user's value still wins over the new default.
    assert_eq!(effective(&manager)["power"]["idleDpmsTimeoutSeconds"], 90);
    assert!(manager.prepare_external_reload().unwrap().is_none());

    // Removing a key from the user's document returns it to the default.
    layers.write_user(&serde_json::json!({}));
    reload(&mut manager);
    assert_eq!(effective(&manager)["power"]["idleDpmsTimeoutSeconds"], 30);
    assert_eq!(user_keys(&layers.user()), ["revision", "version"]);

    // Without the defaults file the user's document stands alone.
    fs::remove_file(layers.defaults_path()).unwrap();
    reload(&mut manager);
    assert_eq!(manager.apps_scale(), 1.0);
}

#[test]
fn invalid_defaults_are_not_used() {
    let layers = Layers::new(
        "invalid",
        serde_json::json!({"keyboard": {"layouts": "us"}}),
    );
    let defaults = SettingsDefaults::at(layers.defaults_path());
    assert!(!defaults.is_layered());
    assert!(defaults.problem().is_some());
    layers.write_user(&serde_json::json!({"version": SETTINGS_SCHEMA_VERSION}));
    let mut manager = layers.load();
    assert_eq!(
        manager.keyboard(),
        &super::super::KeyboardSettings::default()
    );

    // A valid file takes effect live; a broken edit of it keeps the last
    // valid defaults rather than dropping to none.
    layers.write_defaults(&serde_json::json!({"apps": {"scale": 2.0}}));
    reload(&mut manager);
    assert_eq!(manager.apps_scale(), 2.0);
    fs::write(layers.defaults_path(), b"{ not json").unwrap();
    reload(&mut manager);
    assert_eq!(manager.apps_scale(), 2.0);
    assert!(manager.prepare_external_reload().unwrap().is_none());

    // A version from a newer Denial is invalid too.
    layers.write_defaults(&serde_json::json!({"version": SETTINGS_SCHEMA_VERSION + 1}));
    assert!(matches!(
        normalize(&fs::read(layers.defaults_path()).unwrap()),
        Err(SettingsError::Document(_))
    ));
}

#[test]
fn rotation_lock_and_environment_overrides_stay_minimal() {
    let layers = Layers::new(
        "rotation-environment",
        serde_json::json!({
            "rotationLock": {"enabled": false, "orientation": 0},
            "applicationEnvironment": {
                "default": {"QT_SCALE_FACTOR": "1.5"},
                "applications": {"org.example.App.desktop": {"GDK_SCALE": "2"}},
            },
        }),
    );
    let mut manager = layers.load();
    assert_eq!(manager.locked_sensor_rotation(), None);

    // The orientation is captured from the live output, not the defaults.
    manager.current_sensor_rotation = OutputTransform::Rotate90;
    shell_save(&mut manager, |document| {
        document["rotationLock"]["enabled"] = Value::Bool(true);
    });
    assert_eq!(
        layers.user()["rotationLock"],
        serde_json::json!({"enabled": true, "orientation": 90})
    );
    shell_save(&mut manager, |document| {
        document["rotationLock"]["enabled"] = Value::Bool(false);
    });
    assert!(layers.user().get("rotationLock").is_none());

    // Variables merge by name; `null` removes a default variable.
    shell_save(&mut manager, |document| {
        let environment = &mut document["applicationEnvironment"]["default"];
        environment["QT_SCALE_FACTOR"] = Value::Null;
        environment["MOZ_ENABLE_WAYLAND"] = Value::from("1");
    });
    assert_eq!(
        layers.user()["applicationEnvironment"],
        serde_json::json!({"default": {"MOZ_ENABLE_WAYLAND": "1", "QT_SCALE_FACTOR": null}})
    );
    let environment = &effective(&manager)["applicationEnvironment"];
    assert_eq!(environment["default"]["QT_SCALE_FACTOR"], Value::Null);
    assert_eq!(
        environment["applications"]["org.example.App.desktop"]["GDK_SCALE"],
        "2"
    );
}

#[test]
fn a_new_session_takes_the_defaults_over_denials_own() {
    let layers = Layers::new(
        "new-session",
        serde_json::json!({"appearance": {"transparencyMode": "off"}}),
    );
    let manager = layers.load();
    let document = effective(&manager);
    assert_eq!(document["appearance"]["transparencyMode"], "off");
    // Denial's own new-document values stay beneath the system's, and are
    // written, since the defaults file does not hold them.
    let tiles = "denial_desktop.mobile_quick_tiles";
    assert!(document["plugins"][tiles].is_string());
    let user = layers.user();
    assert!(user["plugins"].get(tiles).is_some());
    assert!(user["appearance"].get("transparencyMode").is_none());
}

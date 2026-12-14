//! System-wide settings defaults beneath the user's document.
//!
//! A system can declare its own defaults in
//! `$XDG_CONFIG_DIRS/denial/settings.json` (normally
//! `/etc/xdg/denial/settings.json`); as in the XDG base directory
//! specification, the first directory that has the file wins. The effective
//! document is those defaults with the user's document layered over them:
//! objects merge key by key, and any other user value (an array, a string, a
//! number, a boolean or `null`) replaces the default. deniald writes the
//! user's document with only the values that differ from the defaults, so a
//! value nobody changed keeps following the system.
//!
//! Without a defaults file nothing changes: the user's document is complete,
//! as before.

use std::fs;
use std::path::{Path, PathBuf};

use serde_json::{Map, Value};

use super::{
    MAX_SETTINGS_BYTES, ParsedSettingsDocument, SETTINGS_SCHEMA_VERSION, SettingsError,
    TypedSettings, default_document, document_object, parse_document, parse_document_object,
};

/// The defaults file under each `XDG_CONFIG_DIRS` directory.
const DEFAULTS_FILE: &str = "denial/settings.json";
/// The search path when `XDG_CONFIG_DIRS` is unset or empty.
const DEFAULT_CONFIG_DIRS: &str = "/etc/xdg";
/// Keys only the live session owns. A defaults file cannot set them, and the
/// user's document always carries the schema version and revision.
const SESSION_KEYS: [&str; 2] = ["revision", "rotationLockSupported"];

/// The defaults file as last read: where it was found and what it held.
type Source = Option<(PathBuf, Result<Vec<u8>, String>)>;

#[derive(Clone)]
pub(super) struct SettingsDefaults {
    /// The files searched, in order.
    candidates: Vec<PathBuf>,
    source: Source,
    /// The defaults normalized into a complete document, without a revision;
    /// `None` when there are no valid defaults.
    base: Option<Map<String, Value>>,
    /// Why the defaults file in `source` is not used.
    problem: Option<String>,
}

impl SettingsDefaults {
    /// No defaults layer: the user's document is complete.
    pub(super) fn none() -> Self {
        Self::read(Vec::new())
    }

    /// The first `denial/settings.json` in `$XDG_CONFIG_DIRS`, never the
    /// user's own document.
    pub(super) fn from_environment(user_path: &Path) -> Self {
        let directories = std::env::var_os("XDG_CONFIG_DIRS")
            .filter(|value| !value.is_empty())
            .unwrap_or_else(|| DEFAULT_CONFIG_DIRS.into());
        let candidates = std::env::split_paths(&directories)
            .filter(|directory| directory.is_absolute())
            .map(|directory| directory.join(DEFAULTS_FILE))
            .filter(|candidate| candidate != user_path)
            .collect();
        Self::read(candidates)
    }

    /// The defaults file at `path` alone.
    #[cfg(test)]
    pub(super) fn at(path: PathBuf) -> Self {
        Self::read(vec![path])
    }

    fn read(candidates: Vec<PathBuf>) -> Self {
        let source = read_first(&candidates);
        let (base, problem) = match &source {
            None => (None, None),
            Some((_, Err(error))) => (None, Some(error.clone())),
            Some((_, Ok(bytes))) => match normalize(bytes) {
                Ok(base) => (Some(base), None),
                Err(error) => (None, Some(error.to_string())),
            },
        };
        Self {
            candidates,
            source,
            base,
            problem,
        }
    }

    /// The defaults again when the file changed, appeared or went away. A
    /// changed file that is invalid keeps the last valid defaults, as an
    /// invalid edit of the user's document keeps the last valid settings.
    pub(super) fn reloaded(&self) -> Option<Self> {
        if self.candidates.is_empty() || read_first(&self.candidates) == self.source {
            return None;
        }
        let mut next = Self::read(self.candidates.clone());
        if next.problem.is_some() && next.source.is_some() {
            next.base.clone_from(&self.base);
        }
        Some(next)
    }

    /// The defaults file in use or rejected, if any.
    pub(super) fn path(&self) -> Option<&Path> {
        self.source.as_ref().map(|(path, _)| path.as_path())
    }

    /// Why the defaults file is not used, when it is not.
    pub(super) fn problem(&self) -> Option<&str> {
        self.problem.as_deref()
    }

    pub(super) fn is_layered(&self) -> bool {
        self.base.is_some()
    }

    /// The defaults files whose folder exists, to watch for changes.
    pub(super) fn watch_paths(&self) -> Vec<PathBuf> {
        self.candidates
            .iter()
            .filter(|candidate| candidate.parent().is_some_and(Path::is_dir))
            .cloned()
            .collect()
    }

    /// Parses the user's document over the defaults. Validation runs on the
    /// merged document, so a user value is checked against the defaults it
    /// lands beside.
    pub(super) fn parse_user(&self, bytes: &[u8]) -> Result<ParsedSettingsDocument, SettingsError> {
        match &self.base {
            None => parse_document(bytes),
            Some(base) => parse_document_object(layer(base, document_object(bytes)?)),
        }
    }

    /// The document for a session without a user document: Denial's own
    /// defaults for a new document, with the system's over them.
    pub(super) fn new_document(&self, mobile: bool) -> (Map<String, Value>, u64, TypedSettings) {
        let built_in = default_document(mobile);
        let Some(base) = &self.base else {
            return built_in;
        };
        match parse_document_object(layer(&built_in.0, base.clone())) {
            Ok(parsed) => (parsed.document, parsed.revision, parsed.typed),
            // Each layer is valid alone; keep Denial's own if they clash.
            Err(_) => built_in,
        }
    }

    /// What deniald writes for `effective`: the values that differ from the
    /// defaults, with the schema version and revision. Without defaults, the
    /// whole document.
    pub(super) fn user_document(&self, effective: &Map<String, Value>) -> Map<String, Value> {
        let Some(base) = &self.base else {
            return effective.clone();
        };
        let mut document = overrides(base, effective);
        for key in ["version", "revision"] {
            if let Some(value) = effective.get(key) {
                document.insert(key.to_owned(), value.clone());
            }
        }
        document
    }
}

/// The first candidate that exists, with its bytes or why they could not be
/// read. Symbolic links are followed: system files often are links.
fn read_first(candidates: &[PathBuf]) -> Source {
    candidates.iter().find_map(|candidate| {
        let metadata = match fs::metadata(candidate) {
            Ok(metadata) => metadata,
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => return None,
            Err(error) => return Some((candidate.clone(), Err(error.to_string()))),
        };
        let bytes = if !metadata.is_file() {
            Err("not a regular file".to_owned())
        } else if metadata.len() > MAX_SETTINGS_BYTES as u64 {
            Err(format!("larger than {MAX_SETTINGS_BYTES} bytes"))
        } else {
            fs::read(candidate).map_err(|error| error.to_string())
        };
        Some((candidate.clone(), bytes))
    })
}

/// The defaults as a complete, validated document. The version may be left
/// out; it then means the current schema.
fn normalize(bytes: &[u8]) -> Result<Map<String, Value>, SettingsError> {
    let mut document = document_object(bytes)?;
    for key in SESSION_KEYS {
        document.remove(key);
    }
    document
        .entry("version")
        .or_insert_with(|| Value::from(SETTINGS_SCHEMA_VERSION));
    // Spell out what a missing rotation lock means (locked upright), so a
    // session that keeps it is not recorded as a change.
    if let Value::Object(lock) = document
        .entry("rotationLock")
        .or_insert_with(|| Value::Object(Map::new()))
    {
        lock.entry("enabled").or_insert(Value::Bool(true));
        lock.entry("orientation").or_insert(Value::from(0));
    }
    let mut normalized = parse_document_object(document)?.document;
    normalized.remove("revision");
    Ok(normalized)
}

/// `user` over `base`: objects merge key by key; any other user value
/// replaces the one beneath it.
pub(super) fn layer(base: &Map<String, Value>, user: Map<String, Value>) -> Map<String, Value> {
    let mut merged = base.clone();
    for (key, value) in user {
        let value = match (merged.remove(&key), value) {
            (Some(Value::Object(below)), Value::Object(above)) => {
                Value::Object(layer(&below, above))
            }
            (_, value) => value,
        };
        merged.insert(key, value);
    }
    merged
}

/// The parts of `effective` that differ from `base`. A key `base` has and
/// `effective` lacks is not recorded: the user's document cannot remove a
/// default, only change it.
pub(super) fn overrides(
    base: &Map<String, Value>,
    effective: &Map<String, Value>,
) -> Map<String, Value> {
    let mut changed = Map::new();
    for (key, value) in effective {
        match (base.get(key), value) {
            (Some(Value::Object(below)), Value::Object(above)) => {
                let nested = overrides(below, above);
                if !nested.is_empty() {
                    changed.insert(key.clone(), Value::Object(nested));
                }
            }
            (Some(below), _) if same_value(below, value) => {}
            _ => {
                changed.insert(key.clone(), value.clone());
            }
        }
    }
    changed
}

/// JSON equality with numbers compared by value, so `1` in a hand-written
/// defaults file equals the `1.0` the shell writes back.
fn same_value(left: &Value, right: &Value) -> bool {
    match (left, right) {
        (Value::Number(left), Value::Number(right)) => match (left.as_f64(), right.as_f64()) {
            (Some(left_value), Some(right_value)) if left.is_f64() || right.is_f64() => {
                left_value == right_value
            }
            _ => left == right,
        },
        (Value::Array(left), Value::Array(right)) => {
            left.len() == right.len()
                && left
                    .iter()
                    .zip(right)
                    .all(|(left, right)| same_value(left, right))
        }
        (Value::Object(left), Value::Object(right)) => {
            left.len() == right.len()
                && left.iter().all(|(key, value)| {
                    right.get(key).is_some_and(|other| same_value(value, other))
                })
        }
        _ => left == right,
    }
}

#[cfg(test)]
#[path = "defaults_tests.rs"]
mod tests;

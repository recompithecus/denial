//! `org.freedesktop.impl.portal.FileChooser`: Denial's file picker.
//!
//! The xdg-desktop-portal frontend asks through it when an app opens files,
//! saves one, or saves several into a folder. Each request starts the Polkit
//! agent program as `PROGRAM --file-chooser`, the dialog the app chooser and
//! Access use, over the same private socket (schema 1). The dialog reads
//! folders itself; only the question and the answer cross the socket.
//!
//! | Direction | Type | Fields |
//! | --- | --- | --- |
//! | UI → backend | `hello` | `token` |
//! | Backend → UI | `request` | `schema`, `mode` (`open`, `save`, `saveFiles`), `appId`, `title`, `acceptLabel`, `modal`, `multiple`, `directory`, `filters: [{name, patterns: [{kind: "glob" \| "mime", value}]}]`, `currentFilter` (an index into `filters`, or null), `choices: [{id, label, options: [{id, label}], initial}]`, `currentFolder`, `currentName`, `currentFile`, `files` |
//! | UI → backend | `answer` | `grant` true, `paths` (absolute), `choices: {id: value}`, `filter` (an index, or null) |
//! | UI → backend | `cancel` | no other fields |
//!
//! A choice without options is a boolean, `"true"` or `"false"`. Folders
//! and files are paths as text; a path that is not UTF-8 is left out of the
//! request. An answer may be larger than the other dialogs' (many files):
//! up to [`MAX_ANSWER_BYTES`].
//!
//! The dialog never writes a file. For `saveFiles` it answers one path per
//! name in `files`, in their order, each renamed when that name is already
//! in the folder ("name (1).ext"); the app writes them.

use std::collections::HashMap;

use serde_json::{Value as Json, json};
use tracing::{info, warn};
use zbus::object_server::ObjectServer;
use zbus::zvariant::{OwnedObjectPath, OwnedValue, Value};

use crate::access::{self, Outcome, RESPONSE_DENIED, RESPONSE_ENDED, RESPONSE_GRANTED};

/// The most an answer may hold: some thousands of paths.
pub(crate) const MAX_ANSWER_BYTES: usize = 1 << 20;
/// How the portal tells a glob from a MIME type in a filter's patterns.
const GLOB: u32 = 0;
const MIME: u32 = 1;

/// A filter as the portal serializes it: its name and its patterns.
pub(crate) type Filter = (String, Vec<(u32, String)>);
/// A choice: id, label, options (id, label), the option picked at first.
pub(crate) type Choice = (String, String, Vec<(String, String)>, String);

/// What the app asks for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Mode {
    Open,
    Save,
    SaveFiles,
}

impl Mode {
    fn name(self) -> &'static str {
        match self {
            Mode::Open => "open",
            Mode::Save => "save",
            Mode::SaveFiles => "saveFiles",
        }
    }
}

/// One request: what the dialog is shown, and what its answer is checked
/// against.
#[derive(Debug)]
pub(crate) struct Asked {
    pub(crate) mode: Mode,
    pub(crate) multiple: bool,
    pub(crate) filters: Vec<Filter>,
    pub(crate) choices: Vec<Choice>,
    /// For `saveFiles`, the names to save, in the app's order.
    pub(crate) files: Vec<String>,
    /// The request as the dialog reads it.
    pub(crate) request: Json,
}

/// The request `options` make, for an app's `mode` call.
pub(crate) fn asked(
    mode: Mode,
    app_id: &str,
    title: &str,
    options: &HashMap<String, OwnedValue>,
) -> Asked {
    let get = |key: &str| options.get(key).cloned();
    let text = |key: &str| {
        get(key)
            .and_then(|value| String::try_from(value).ok())
            .unwrap_or_default()
    };
    let flag = |key: &str, default: bool| {
        get(key)
            .and_then(|value| bool::try_from(value).ok())
            .unwrap_or(default)
    };
    let bytes = |key: &str| get(key).and_then(|value| Vec::<u8>::try_from(value).ok());
    let path = |key: &str| bytes(key).and_then(|bytes| absolute_path(&bytes));
    // Saving takes no multiple or directory.
    let multiple = mode == Mode::Open && flag("multiple", false);
    let directory = mode == Mode::Open && flag("directory", false);
    let mut filters: Vec<Filter> = match mode {
        Mode::SaveFiles => Vec::new(),
        _ => get("filters")
            .and_then(|value| Vec::<Filter>::try_from(value).ok())
            .unwrap_or_default(),
    };
    let current: Option<Filter> = match mode {
        Mode::SaveFiles => None,
        _ => get("current_filter").and_then(|value| Filter::try_from(value).ok()),
    };
    let current_filter = current.map(|current| {
        filters
            .iter()
            .position(|filter| *filter == current)
            .unwrap_or_else(|| {
                // A filter of its own: shown with the others, picked.
                filters.push(current);
                filters.len() - 1
            })
    });
    let choices: Vec<Choice> = get("choices")
        .and_then(|value| Vec::<Choice>::try_from(value).ok())
        .unwrap_or_default();
    let files: Vec<String> = match mode {
        Mode::SaveFiles => get("files")
            .and_then(|value| Vec::<Vec<u8>>::try_from(value).ok())
            .unwrap_or_default()
            .iter()
            .filter_map(|name| file_name(name))
            .collect(),
        _ => Vec::new(),
    };
    let current_name = match mode {
        Mode::Save => text("current_name"),
        _ => String::new(),
    };
    let current_file = match mode {
        Mode::Save => path("current_file"),
        _ => None,
    };
    let request = json!({
        "type": "request",
        "schema": access::SCHEMA,
        "mode": mode.name(),
        "appId": app_id,
        "title": title,
        "acceptLabel": text("accept_label"),
        "modal": flag("modal", true),
        "multiple": multiple,
        "directory": directory,
        "filters": filters.iter().map(filter_json).collect::<Vec<_>>(),
        "currentFilter": current_filter,
        "choices": choices.iter().map(|(id, label, options, initial)| json!({
            "id": id,
            "label": label,
            "options": options.iter().map(|(id, label)| json!({"id": id, "label": label})).collect::<Vec<_>>(),
            "initial": initial,
        })).collect::<Vec<_>>(),
        "currentFolder": path("current_folder"),
        "currentName": current_name,
        "currentFile": current_file,
        "files": files,
    });
    Asked {
        mode,
        multiple,
        filters,
        choices,
        files,
        request,
    }
}

fn filter_json((name, patterns): &Filter) -> Json {
    json!({
        "name": name,
        "patterns": patterns
            .iter()
            .filter_map(|(kind, value)| {
                let kind = match *kind {
                    GLOB => "glob",
                    MIME => "mime",
                    _ => return None,
                };
                Some(json!({"kind": kind, "value": value}))
            })
            .collect::<Vec<_>>(),
    })
}

/// The text of a path the portal sends as bytes, with or without its
/// closing nul: absolute and UTF-8, else nothing.
pub(crate) fn absolute_path(bytes: &[u8]) -> Option<String> {
    let text = std::str::from_utf8(without_nul(bytes)).ok()?;
    text.starts_with('/').then(|| text.to_owned())
}

/// A file name the portal sends as bytes: one component, UTF-8.
fn file_name(bytes: &[u8]) -> Option<String> {
    let text = std::str::from_utf8(without_nul(bytes)).ok()?;
    let ok = !text.is_empty() && !text.contains('/') && text != "." && text != "..";
    ok.then(|| text.to_owned())
}

fn without_nul(bytes: &[u8]) -> &[u8] {
    let end = bytes
        .iter()
        .rposition(|byte| *byte != 0)
        .map_or(0, |last| last + 1);
    &bytes[..end]
}

/// `file://` and `path`, its bytes outside the unreserved set and `/`
/// percent-encoded; nothing for a path that is not absolute and plain
/// (no `.`, `..` or empty parts), which the portal cannot normalize.
pub(crate) fn file_uri(path: &str) -> Option<String> {
    let plain = path.starts_with('/')
        && !path.contains('\0')
        && !path.contains("//")
        && !path[1..].split('/').any(|part| part == "." || part == "..");
    if !plain {
        return None;
    }
    let mut uri = String::from("file://");
    for byte in path.bytes() {
        match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' | b'/' => {
                uri.push(byte as char);
            }
            _ => uri.push_str(&format!("%{byte:02X}")),
        }
    }
    Some(uri)
}

/// What the portal returns for `asked`, from the dialog's `outcome`.
pub(crate) fn reply(asked: &Asked, outcome: Outcome) -> (u32, HashMap<String, OwnedValue>) {
    let (selected, message) = match outcome {
        Outcome::Ended => return (RESPONSE_ENDED, HashMap::new()),
        Outcome::Answered { granted: false, .. } => return (RESPONSE_DENIED, HashMap::new()),
        Outcome::Answered {
            selected, message, ..
        } => (selected, message),
    };
    let paths: Vec<&str> = message["paths"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(Json::as_str)
        .collect();
    let uris: Vec<String> = paths.iter().filter_map(|path| file_uri(path)).collect();
    let expected = match asked.mode {
        Mode::Open if asked.multiple => !uris.is_empty(),
        Mode::Open | Mode::Save => uris.len() == 1,
        Mode::SaveFiles => uris.len() == asked.files.len() && !uris.is_empty(),
    };
    if !expected || uris.len() != paths.len() {
        warn!(mode = asked.mode.name(), answered = paths.len(), "file chooser answered with paths it could not use");
        return (RESPONSE_ENDED, HashMap::new());
    }
    let mut results = HashMap::new();
    insert(&mut results, "uris", Value::from(uris));
    if !asked.choices.is_empty() {
        // Every choice the app offered, as the user left it.
        let choices: Vec<(String, String)> = asked
            .choices
            .iter()
            .map(|(id, _, options, initial)| {
                let value = selected
                    .get(id)
                    .filter(|value| valid_choice(options, value))
                    .cloned()
                    .unwrap_or_else(|| initial.clone());
                (id.clone(), value)
            })
            .collect();
        insert(&mut results, "choices", Value::from(choices));
    }
    let filter = message["filter"]
        .as_u64()
        .and_then(|index| asked.filters.get(usize::try_from(index).ok()?));
    if let Some(filter) = filter {
        insert(&mut results, "current_filter", Value::from(filter.clone()));
    }
    info!(mode = asked.mode.name(), files = paths.len(), "file chooser answered");
    (RESPONSE_GRANTED, results)
}

/// A boolean's value is "true" or "false"; another's is one of its options.
fn valid_choice(options: &[(String, String)], value: &str) -> bool {
    if options.is_empty() {
        value == "true" || value == "false"
    } else {
        options.iter().any(|(id, _)| id == value)
    }
}

fn insert(results: &mut HashMap<String, OwnedValue>, key: &str, value: Value<'_>) {
    match OwnedValue::try_from(value) {
        Ok(value) => {
            results.insert(key.to_owned(), value);
        }
        Err(error) => warn!(%error, key, "could not return a file chooser result"),
    }
}

pub(crate) struct FileChooserInterface {
    /// The program that draws the dialog when started with `--file-chooser`.
    pub(crate) dialog: std::path::PathBuf,
}

impl FileChooserInterface {
    async fn choose(
        &self,
        server: &ObjectServer,
        handle: OwnedObjectPath,
        mode: Mode,
        app_id: &str,
        title: &str,
        options: &HashMap<String, OwnedValue>,
    ) -> (u32, HashMap<String, OwnedValue>) {
        let asked = asked(mode, app_id, title, options);
        let outcome = access::ask_through_within(
            server,
            &handle,
            &self.dialog,
            "--file-chooser",
            asked.request.clone(),
            None,
            MAX_ANSWER_BYTES,
        )
        .await;
        reply(&asked, outcome)
    }
}

#[zbus::interface(
    name = "org.freedesktop.impl.portal.FileChooser",
    introspection_docs = false
)]
impl FileChooserInterface {
    #[zbus(name = "OpenFile", out_args("response", "results"))]
    async fn open_file(
        &self,
        #[zbus(object_server)] server: &ObjectServer,
        handle: OwnedObjectPath,
        app_id: String,
        _parent_window: String,
        title: String,
        options: HashMap<String, OwnedValue>,
    ) -> (u32, HashMap<String, OwnedValue>) {
        self.choose(server, handle, Mode::Open, &app_id, &title, &options)
            .await
    }

    #[zbus(name = "SaveFile", out_args("response", "results"))]
    async fn save_file(
        &self,
        #[zbus(object_server)] server: &ObjectServer,
        handle: OwnedObjectPath,
        app_id: String,
        _parent_window: String,
        title: String,
        options: HashMap<String, OwnedValue>,
    ) -> (u32, HashMap<String, OwnedValue>) {
        self.choose(server, handle, Mode::Save, &app_id, &title, &options)
            .await
    }

    #[zbus(name = "SaveFiles", out_args("response", "results"))]
    async fn save_files(
        &self,
        #[zbus(object_server)] server: &ObjectServer,
        handle: OwnedObjectPath,
        app_id: String,
        _parent_window: String,
        title: String,
        options: HashMap<String, OwnedValue>,
    ) -> (u32, HashMap<String, OwnedValue>) {
        self.choose(server, handle, Mode::SaveFiles, &app_id, &title, &options)
            .await
    }
}

#[cfg(test)]
#[path = "file_chooser_tests.rs"]
mod tests;

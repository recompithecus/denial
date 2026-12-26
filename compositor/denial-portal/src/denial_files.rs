//! `org.freedesktop.impl.portal.desktop.denial-files`: a second portal
//! backend that serves `org.freedesktop.impl.portal.FileChooser` alone, in
//! the Denial Files picker.
//!
//! `denial-portal --denial-files` is this backend. It answers the same
//! request as `denial`'s FileChooser (`file_chooser.rs`), through the same
//! dialog program, started as `PROGRAM --denial-files` instead of
//! `PROGRAM --file-chooser`. `denial-files.portal` names it, so
//! xdg-desktop-portal uses it when the `FileChooser` line of a
//! `portals.conf` does (`org.freedesktop.impl.portal.FileChooser=denial-files;gtk`).
//! It has no `UseIn`: nothing picks it but that line.
//!
//! It does not talk to deniald: it needs no theme, input or inhibitors, so
//! it starts without the compositor and runs until its session stops it.

use std::error::Error;
use std::path::PathBuf;

use tracing::info;
use zbus::blocking::Connection;
use zbus::blocking::connection::Builder as ConnectionBuilder;

use crate::OBJECT_PATH;
use crate::file_chooser::FileChooserInterface;

pub(crate) const SERVICE_NAME: &str = "org.freedesktop.impl.portal.desktop.denial-files";
/// What the dialog program is started with.
const ARGUMENT: &str = "--denial-files";

/// Owns the name and serves FileChooser on `builder`'s bus.
fn connect(builder: ConnectionBuilder<'_>, dialog: PathBuf) -> zbus::Result<Connection> {
    builder
        .name(SERVICE_NAME)?
        .serve_at(
            OBJECT_PATH,
            FileChooserInterface::with_argument(dialog, ARGUMENT),
        )?
        .build()
}

/// Serves until the process is stopped.
pub(crate) fn serve(dialog: PathBuf) -> Result<(), Box<dyn Error>> {
    let _connection = connect(ConnectionBuilder::session()?, dialog)?;
    info!(service = SERVICE_NAME, "Denial Files portal backend ready");
    // zbus answers calls on its own thread.
    loop {
        std::thread::park();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;
    use std::fs;
    use std::os::unix::fs::PermissionsExt;
    use zbus::zvariant::{ObjectPath, OwnedValue};

    /// On a private bus: the name serves FileChooser and nothing else, and
    /// a request starts the dialog program as `PROGRAM --denial-files`.
    #[test]
    fn serves_file_chooser_alone_through_the_denial_files_dialog() {
        if std::env::var_os("DENIAL_PORTAL_TEST_BUS").is_none() {
            return;
        }
        let directory = tempfile::tempdir().expect("scratch directory");
        let said = directory.path().join("argument");
        // A dialog that writes what it was started with and leaves without
        // an answer: the request ends.
        let dialog = directory.path().join("dialog");
        fs::write(
            &dialog,
            format!("#!/bin/sh\nprintf '%s' \"$1\" > '{}'\n", said.display()),
        )
        .expect("write the dialog");
        fs::set_permissions(&dialog, fs::Permissions::from_mode(0o755)).expect("make it runnable");

        let _server = connect(
            ConnectionBuilder::session().expect("session bus"),
            dialog,
        )
        .expect("serve FileChooser");
        let client = Connection::session().expect("client connection");

        let introspection: String = client
            .call_method(
                Some(SERVICE_NAME),
                OBJECT_PATH,
                Some("org.freedesktop.DBus.Introspectable"),
                "Introspect",
                &(),
            )
            .expect("introspect")
            .body()
            .deserialize()
            .expect("introspection text");
        assert!(introspection.contains("org.freedesktop.impl.portal.FileChooser"));
        assert!(!introspection.contains("org.freedesktop.impl.portal.Settings"));
        assert!(!introspection.contains("org.freedesktop.impl.portal.Access"));

        let handle = ObjectPath::try_from("/org/freedesktop/portal/desktop/request/1_1/t")
            .expect("handle");
        let reply = client
            .call_method(
                Some(SERVICE_NAME),
                OBJECT_PATH,
                Some("org.freedesktop.impl.portal.FileChooser"),
                "OpenFile",
                &(
                    handle,
                    "org.example.App",
                    "",
                    "Open",
                    HashMap::<String, OwnedValue>::new(),
                ),
            )
            .expect("OpenFile");
        let (response, _): (u32, HashMap<String, OwnedValue>) =
            reply.body().deserialize().expect("OpenFile reply");
        assert_eq!(response, crate::access::RESPONSE_ENDED);
        assert_eq!(
            fs::read_to_string(&said).expect("the dialog ran"),
            "--denial-files"
        );
    }
}

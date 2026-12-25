//! Not a duplicate of upstream's PIN hook (1a4895c0, #417): the hook hands
//! the PIN to the denial-pin PAM service, and this step is the fallback for
//! a keyring the PIN did not open (no denial-pin service, a keyring on the
//! account password or an old PIN, a daemon that was not running). Without
//! it, Settings' "Ask after a restart" does nothing.
//!
//! The keyring step after a restart (`lockScreen.keyringAfterRestart`, on
//! unless turned off): at the first unlock since the phone started, when
//! the user has a lock PIN, Denial asks the Secret Service to unlock the
//! default collection with the standard `Unlock` call. Where the denial-pin
//! PAM service is set up, the PIN itself goes to it right after the unlock
//! and may open the keyring (denial#417): the step waits for that hand-off
//! first, a few seconds at most, and leaves an open keyring alone. A keyring
//! the PIN did not open (locked with the account password, or an old PIN)
//! is asked for through the session's keyring prompter, Denial's own card,
//! which words what it asks for; Later on the card leaves the keyring locked
//! and the next app that needs a key asks again.
//!
//! Nothing here knows the password or a key. Nothing locks the keyring
//! again when the screen locks: it stays unlocked until the phone restarts
//! or the user locks it in Settings. A keyring that is already unlocked, or
//! that does not exist yet, is left alone.
//!
//! Once per boot: `$XDG_RUNTIME_DIR/denial/keyring-after-restart` records
//! that the step ran, and the runtime folder goes with the restart. Before
//! asking, the step leaves `$XDG_RUNTIME_DIR/denial-ai/after-restart`, so the
//! prompter words its card for this moment ("Unlock your keyring too",
//! Later); the hint only changes words, never who may unlock.
//!
//! The work runs on a thread of its own: the PIN record and the session bus
//! are never read on the compositor's thread.

use std::fs::{DirBuilder, OpenOptions};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};

use tracing::{debug, info};
use zbus::zvariant::OwnedObjectPath;

use crate::authentication;
use crate::runtime_state::RuntimeState;

const SECRETS: &str = "org.freedesktop.secrets";
const SERVICE_PATH: &str = "/org/freedesktop/secrets";
const SERVICE: &str = "org.freedesktop.Secret.Service";
const COLLECTION: &str = "org.freedesktop.Secret.Collection";
const PROMPT: &str = "org.freedesktop.Secret.Prompt";
/// The longest the step waits for the PIN's hand-off to the denial-pin PAM
/// service (measured: under 30 ms with gnome-keyring).
const HAND_OFF_WAIT: std::time::Duration = std::time::Duration::from_secs(5);
/// The window id the prompt is shown for: a hint for the card's words.
const WINDOW: &str = "denial:app=org.denialwm.LockScreen;for=restart";

/// The step starts at most once in this deniald.
static STARTED: AtomicBool = AtomicBool::new(false);

/// Called as the session unlocks.
pub(super) fn after_unlock(events: &RuntimeState) {
    if !events.frontend().settings.keyring_after_restart() {
        return;
    }
    let Some(runtime) = runtime_dir() else {
        return;
    };
    if STARTED.swap(true, Ordering::AcqRel) {
        return;
    }
    let spawned = std::thread::Builder::new()
        .name("keyring-step".into())
        .spawn(move || step(&runtime));
    if let Err(error) = spawned {
        debug!(%error, "could not start the keyring step");
    }
}

fn runtime_dir() -> Option<PathBuf> {
    let runtime = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR")?);
    runtime.is_absolute().then_some(runtime)
}

/// What the step does at this unlock.
#[derive(Debug, PartialEq, Eq)]
pub(super) enum Plan {
    /// It already ran since the phone started.
    Done,
    /// No lock PIN: a password unlock is a different path (denial#417).
    NoPin,
    Ask,
}

pub(super) fn plan(already: bool, pin_length: u32) -> Plan {
    match (already, pin_length) {
        (true, _) => Plan::Done,
        (false, 0) => Plan::NoPin,
        _ => Plan::Ask,
    }
}

fn step(runtime: &Path) {
    let marker = runtime.join("denial").join("keyring-after-restart");
    let already = marker.exists();
    match plan(already, authentication::configured_pin_length()) {
        Plan::Done => return,
        Plan::NoPin => {
            debug!("no lock PIN: the keyring step does not ask");
        }
        Plan::Ask => {
            if !authentication::wait_for_pin_hand_off(HAND_OFF_WAIT) {
                debug!("keyring step: the PIN's hand-off is still running; looking anyway");
            }
            match async_io::block_on(unlock(runtime)) {
                Ok(asked) => info!(asked, "keyring step after the restart"),
                Err(error) => debug!(%error, "keyring step: no Secret Service to ask"),
            }
        }
    }
    if let Err(error) = touch(&marker) {
        debug!(%error, "could not record the keyring step");
    }
}

/// Unlocks the default collection if there is one and it is locked: the
/// daemon's prompt runs on the keyring prompter. Whether a prompt started.
async fn unlock(runtime: &Path) -> zbus::Result<bool> {
    let connection = zbus::Connection::session().await?;
    let service = zbus::Proxy::new(&connection, SECRETS, SERVICE_PATH, SERVICE).await?;
    let collection: OwnedObjectPath = service.call("ReadAlias", &("default",)).await?;
    if collection.as_str() == "/" {
        return Ok(false);
    }
    let locked: bool = zbus::Proxy::new(&connection, SECRETS, collection.as_str(), COLLECTION)
        .await?
        .get_property("Locked")
        .await?;
    if !locked {
        return Ok(false);
    }
    let hint = runtime.join("denial-ai").join("after-restart");
    if let Err(error) = touch(&hint) {
        debug!(%error, "could not leave the after-restart hint");
    }
    let (_, prompt): (Vec<OwnedObjectPath>, OwnedObjectPath) =
        service.call("Unlock", &(vec![&collection],)).await?;
    if prompt.as_str() == "/" {
        return Ok(false);
    }
    // The prompt runs in the daemon and the prompter; its outcome is theirs.
    zbus::Proxy::new(&connection, SECRETS, prompt.as_str(), PROMPT)
        .await?
        .call::<_, _, ()>("Prompt", &(WINDOW,))
        .await?;
    Ok(true)
}

/// An empty file the user alone may read, in a folder of mode 0700.
fn touch(path: &Path) -> std::io::Result<()> {
    if let Some(folder) = path.parent() {
        DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(folder)?;
    }
    OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(0o600)
        .open(path)
        .map(drop)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    #[test]
    fn asks_once_and_only_with_a_pin() {
        assert_eq!(plan(false, 6), Plan::Ask);
        assert_eq!(plan(true, 6), Plan::Done);
        assert_eq!(plan(false, 0), Plan::NoPin);
    }

    #[test]
    fn markers_are_private() {
        use std::os::unix::fs::PermissionsExt;
        let folder = std::env::temp_dir().join(format!("keyring-step-{}", std::process::id()));
        let marker = folder.join("denial-ai").join("after-restart");
        touch(&marker).unwrap();
        touch(&marker).unwrap();
        assert_eq!(
            fs::metadata(&marker).unwrap().permissions().mode() & 0o777,
            0o600
        );
        let dir = fs::metadata(marker.parent().unwrap())
            .unwrap()
            .permissions()
            .mode();
        assert_eq!(dir & 0o777, 0o700);
        fs::remove_dir_all(folder).unwrap();
    }
}

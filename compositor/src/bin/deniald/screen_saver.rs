//! Native `org.freedesktop.ScreenSaver` inhibition.
//!
//! X11 games, SDL and browsers on Xwayland keep the screen on through this
//! session-bus interface rather than `zwp_idle_inhibit_manager_v1`. Each
//! `Inhibit` returns a cookie that `UnInhibit` releases, and an app that leaves
//! the bus releases every cookie it holds. While any cookie is held, idling
//! treats the session as a visible Wayland idle inhibitor does. When another
//! program already owns the name, Denial leaves it with that program.

use std::collections::HashMap;
use std::sync::{Arc, Mutex, PoisonError};

use futures_lite::StreamExt;
use tracing::{debug, info, warn};
use zbus::connection::Builder as ConnectionBuilder;
use zbus::fdo::{DBusProxy, RequestNameFlags};
use zbus::message::Header;
use zbus::names::UniqueName;

const SERVICE_NAME: &str = "org.freedesktop.ScreenSaver";
/// Freedesktop's path and the older one that KDE and SDL also call.
const OBJECT_PATHS: [&str; 2] = ["/org/freedesktop/ScreenSaver", "/ScreenSaver"];
const MAX_INHIBITS: usize = 256;

type Publish = Arc<dyn Fn(bool) + Send + Sync>;

/// Process-lifetime handle: dropping it leaves the bus and its inhibits.
pub(super) struct ScreenSaverService {
    _worker: denial_platform::services::Task<()>,
}

impl ScreenSaverService {
    /// Serves the interface on the shared `denial-services` executor.
    /// `publish` receives whether any app holds an inhibit, on every change.
    pub(super) fn start(publish: impl Fn(bool) + Send + Sync + 'static) -> std::io::Result<Self> {
        let publish: Publish = Arc::new(publish);
        let worker = denial_platform::services::spawn(async move {
            if let Err(error) = serve(publish).await {
                warn!(%error, "Denial screen saver service stopped");
            }
        })?;
        Ok(Self { _worker: worker })
    }
}

async fn serve(publish: Publish) -> zbus::Result<()> {
    let inhibits = SharedInhibits {
        inhibits: Arc::default(),
        publish,
    };
    let connection = ConnectionBuilder::session()?.build().await?;
    let bus = DBusProxy::new(&connection).await?;
    // Watch apps leave before taking the name, so no departure is missed.
    let mut departures = bus.receive_name_owner_changed_with_args(&[(2, "")]).await?;
    for path in OBJECT_PATHS {
        let interface = ScreenSaverInterface {
            inhibits: inhibits.clone(),
            bus: bus.clone(),
        };
        connection.object_server().at(path, interface).await?;
    }
    match connection
        .request_name_with_flags(SERVICE_NAME, RequestNameFlags::DoNotQueue.into())
        .await
    {
        Ok(_) => info!(
            service = SERVICE_NAME,
            "Denial screen saver service acquired D-Bus name"
        ),
        Err(zbus::Error::NameTaken) => {
            info!(
                service = SERVICE_NAME,
                "another program owns the screen saver service; Denial leaves it"
            );
            return Ok(());
        }
        Err(error) => return Err(error),
    }
    while let Some(departure) = departures.next().await {
        let Ok(args) = departure.args() else {
            continue;
        };
        let client = args.name().as_str();
        let released = inhibits.update(|inhibits| inhibits.release_client(client));
        if released > 0 {
            info!(
                client,
                released, "an app left the bus and released its screen saver inhibits"
            );
        }
    }
    Ok(())
}

#[derive(Clone)]
struct SharedInhibits {
    inhibits: Arc<Mutex<Inhibits>>,
    publish: Publish,
}

impl SharedInhibits {
    /// Applies `change` and publishes whether inhibits are held when that
    /// changed. Publishing under the lock keeps the published order.
    fn update<T>(&self, change: impl FnOnce(&mut Inhibits) -> T) -> T {
        let mut inhibits = self.inhibits.lock().unwrap_or_else(PoisonError::into_inner);
        let held = inhibits.held();
        let result = change(&mut inhibits);
        if inhibits.held() != held {
            (self.publish)(inhibits.held());
        }
        result
    }
}

/// The held inhibits by cookie, each with the unique bus name of its app.
#[derive(Debug, Default)]
struct Inhibits {
    clients: HashMap<u32, String>,
    last_cookie: u32,
}

impl Inhibits {
    fn held(&self) -> bool {
        !self.clients.is_empty()
    }

    /// A new cookie for `client`, or `None` once [`MAX_INHIBITS`] are held.
    fn inhibit(&mut self, client: &str) -> Option<u32> {
        if self.clients.len() >= MAX_INHIBITS {
            return None;
        }
        // Zero is never a cookie, and a wrapped counter skips held ones.
        loop {
            self.last_cookie = self.last_cookie.wrapping_add(1);
            if self.last_cookie != 0 && !self.clients.contains_key(&self.last_cookie) {
                break;
            }
        }
        self.clients.insert(self.last_cookie, client.to_owned());
        Some(self.last_cookie)
    }

    /// Releases `cookie` when `client` holds it.
    fn uninhibit(&mut self, client: &str, cookie: u32) -> bool {
        if self
            .clients
            .get(&cookie)
            .is_some_and(|owner| owner == client)
        {
            self.clients.remove(&cookie);
            true
        } else {
            false
        }
    }

    /// Releases every cookie `client` holds and returns how many.
    fn release_client(&mut self, client: &str) -> usize {
        let held = self.clients.len();
        self.clients.retain(|_, owner| owner != client);
        held - self.clients.len()
    }
}

struct ScreenSaverInterface {
    inhibits: SharedInhibits,
    bus: DBusProxy<'static>,
}

#[zbus::interface(
    name = "org.freedesktop.ScreenSaver",
    spawn = false,
    introspection_docs = false
)]
impl ScreenSaverInterface {
    #[zbus(name = "Inhibit", out_args("cookie"))]
    async fn inhibit(
        &self,
        application_name: String,
        reason_for_inhibit: String,
        #[zbus(header)] header: Header<'_>,
    ) -> zbus::fdo::Result<u32> {
        let client: UniqueName<'static> = header
            .sender()
            .ok_or_else(|| zbus::fdo::Error::Failed("the call has no sender".into()))?
            .to_owned();
        let cookie = self
            .inhibits
            .update(|inhibits| inhibits.inhibit(client.as_str()))
            .ok_or_else(|| zbus::fdo::Error::LimitsExceeded("too many inhibits".into()))?;
        info!(
            cookie,
            application_name, reason_for_inhibit, "an app inhibits the screen saver"
        );
        // An app that left before its cookie was stored has no departure
        // left to release it.
        let present = self.bus.name_has_owner(client.clone().into()).await?;
        if !present {
            self.inhibits
                .update(|inhibits| inhibits.release_client(client.as_str()));
        }
        Ok(cookie)
    }

    #[zbus(name = "UnInhibit")]
    fn un_inhibit(&self, cookie: u32, #[zbus(header)] header: Header<'_>) {
        let client = header.sender().map(ToString::to_string).unwrap_or_default();
        if self
            .inhibits
            .update(|inhibits| inhibits.uninhibit(&client, cookie))
        {
            info!(cookie, "an app released its screen saver inhibit");
        } else {
            debug!(cookie, %client, "ignored an unknown screen saver cookie");
        }
    }
}

#[cfg(test)]
#[path = "screen_saver/tests.rs"]
mod tests;

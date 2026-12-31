//! The compositor only submits changed window state. The worker owns the
//! reporter connection and follows the user manager even for windowless apps.
#[path = "netgate/media.rs"]
mod media;
#[path = "netgate/snapshot.rs"]
mod snapshot;

use super::{RuntimeState, memory_protection::control_group, wayland_frontend::is_droidloom};
use async_channel::{Receiver, Sender};
use futures_lite::{FutureExt, StreamExt};
use snapshot::{Apps, Report};
pub(crate) use snapshot::{Scene, Window};
use std::path::Path;
use std::time::Duration;
use zbus::{Connection, Proxy, fdo::DBusProxy, zvariant::OwnedObjectPath};

const SERVICE: &str = "org.netgate";
const PATH: &str = "/org/netgate";
const POLICY: &str = "org.netgate.Policy1";
const SYSTEMD: &str = "org.freedesktop.systemd1";

#[derive(Default)]
pub(super) struct Reporter {
    tx: Option<Sender<Scene>>,
    last: Option<Scene>,
    focus_dirty: bool,
}

impl Reporter {
    pub(crate) fn focus_changed(&mut self) {
        self.focus_dirty = true;
    }
}

pub(super) fn synchronize(state: &mut RuntimeState, lit: bool) {
    let Some(frontend) = state.wayland.as_ref() else {
        return;
    };
    let active = lit && state.lifecycle.seat_active() && !state.secure_session_locked();
    let reporter = &mut state.netgate;
    if !std::mem::take(&mut reporter.focus_dirty)
        && !frontend.apps_changed()
        && reporter.last.as_ref().is_some_and(|s| s.active == active)
    {
        return;
    }
    let mut scene = frontend.app_scene(active);
    if frontend.app_overlay()
        && let Some(previous) = &reporter.last
    {
        scene.overlay(previous);
    }
    if reporter.last.as_ref() == Some(&scene) {
        return;
    }
    let tx = reporter.tx.get_or_insert_with(|| {
        let (tx, rx) = async_channel::bounded(1);
        let _ = std::thread::Builder::new()
            .name("app-reports".into())
            .spawn(move || {
                if let Err(error) = async_io::block_on(watch(rx)) {
                    tracing::debug!(%error,"app reporting stopped");
                }
            });
        tx
    });
    let _ = tx.force_send(scene.clone());
    reporter.last = Some(scene);
}

async fn watch(rx: Receiver<Scene>) -> zbus::Result<()> {
    let bus = zbus::connection::Builder::system()?
        .method_timeout(Duration::from_secs(3))
        .build()
        .await?;
    let dbus = DBusProxy::new(&bus).await?;
    let mut owners = dbus
        .receive_name_owner_changed_with_args(&[(0, SERVICE)])
        .await?;
    let name = zbus::names::BusName::try_from(SERVICE)?;
    let mut scene = rx.recv().await.unwrap_or_default();
    loop {
        // Query after subscription, also after a replacement with no gap.
        let owner = dbus.get_name_owner(name.clone()).await.ok();
        let changed = async { owners.next().await.is_some() };
        let keep = if let Some(owner) = owner {
            changed
                .or(async {
                    report(&bus, owner.as_str(), &rx, &mut scene).await;
                    false
                })
                .await
        } else {
            changed
                .or(async {
                    while let Ok(latest) = rx.recv().await {
                        scene = latest;
                    }
                    false
                })
                .await
        };
        if !keep {
            return Ok(());
        }
        if let Ok(latest) = rx.try_recv() {
            scene = latest;
        }
    }
}

async fn manager() -> zbus::Result<Proxy<'static>> {
    let bus = zbus::connection::Builder::session()?
        .method_timeout(Duration::from_secs(3))
        .build()
        .await?;
    Proxy::new_owned(
        bus,
        SYSTEMD,
        "/org/freedesktop/systemd1",
        "org.freedesktop.systemd1.Manager",
    )
    .await
}

async fn report(bus: &Connection, owner: &str, rx: &Receiver<Scene>, scene: &mut Scene) {
    // SAFETY: getuid has no preconditions.
    let uid = unsafe { libc::getuid() };
    let prefix = format!("/user.slice/user-{uid}.slice/user@{uid}.service/app.slice/");
    // A full zbus signal queue stalls all replies on that connection. Keep
    // requests on a connection with no subscriptions and drain both unit
    // streams even while ListUnitsByPatterns or Report is outstanding.
    let (tx, changes) = async_channel::bounded(1);
    let signals = async {
        if let Ok(source) = manager().await {
            if let Ok((mut created, mut removed)) = subscribe(&source).await {
                // Close the gap between the first scan and subscription.
                let _ = tx.try_send(());
                while let Some(msg) = created.next().race(removed.next()).await {
                    if let Ok((name, _)) = msg.body().deserialize::<(String, OwnedObjectPath)>()
                        && (name.ends_with(".scope") || name.ends_with(".service"))
                    {
                        let _ = tx.try_send(());
                    }
                }
            }
        }
        std::future::pending().await
    };
    signals
        .or(publish(bus, owner, rx, scene, uid, &prefix, &changes))
        .await;
}

// netgate resolves paths to inode numbers only when Report is called.
// The wire payload can stay identical across a cgroup replacement.
#[derive(Debug, PartialEq, Eq)]
struct Registration {
    report: Report,
    inodes: std::collections::BTreeMap<String, u64>,
}

fn inode(root: &Path, path: &str) -> Option<u64> {
    use std::os::unix::fs::MetadataExt;
    let meta = root.join(path).metadata().ok()?;
    meta.is_dir().then(|| meta.ino())
}

impl Registration {
    fn new(root: &Path, mut report: Report) -> Self {
        let mut inodes = std::collections::BTreeMap::new();
        report.apps.retain(|path, _| {
            let Some(id) = inode(root, path) else {
                return false;
            };
            inodes.insert(path.clone(), id);
            true
        });
        Self { report, inodes }
    }

    fn live(&self, root: &Path) -> Apps {
        self.report
            .apps
            .iter()
            .filter(|(path, _)| inode(root, path).as_ref() == self.inodes.get(*path))
            .map(|(path, app)| (path.clone(), app.clone()))
            .collect()
    }
}

async fn discover(queries: &mut Option<Proxy<'static>>, prefix: &str) -> zbus::Result<Apps> {
    let proxy = match queries {
        Some(proxy) => proxy,
        None => queries.insert(manager().await?),
    };
    scopes(proxy, prefix).await
}

async fn publish(
    bus: &Connection,
    owner: &str,
    rx: &Receiver<Scene>,
    scene: &mut Scene,
    uid: u32,
    prefix: &str,
    changes: &Receiver<()>,
) {
    let mut queries = None;
    let players = manager().await.ok();
    let mut media = match &players {
        Some(m) => media::Media::new(m.connection()).await.ok(),
        None => None,
    };
    let mut sent: Option<Registration> = None;
    let mut warned = false;
    let mut lookup_warned = false;
    let root = format!("/sys/fs/cgroup{prefix}");
    let mut delay = Duration::from_millis(200);
    let root = Path::new(&root);
    loop {
        if let Ok(latest) = rx.try_recv() {
            *scene = latest;
        }
        // A failed lookup is not an empty snapshot. Leave the previous
        // registration in force while reconnecting, without a busy loop.
        let discovered = match discover(&mut queries, prefix).await {
            Ok(apps) => apps,
            Err(error) => {
                if !lookup_warned {
                    tracing::warn!(%error,"could not list application scopes; retrying");
                    lookup_warned = true;
                }
                queries = None;
                async_io::Timer::after(delay).await;
                delay = (delay * 2).min(Duration::from_secs(3));
                continue;
            }
        };
        delay = Duration::from_millis(200);
        let mut known = sent
            .as_ref()
            .map(|last| last.live(root))
            .unwrap_or_default();
        known.extend(discovered);
        let own = control_group("self");
        let path = |pid: i32| {
            control_group(pid)
                .filter(|g| Some(g) != own.as_ref())
                .and_then(|g| snapshot::relative(&g, prefix))
        };
        let mut next = snapshot::build(scene, known, |pid| (path(pid), is_droidloom(pid)));
        if let (Some(media), Some(manager)) = (&mut media, &players) {
            media.apply(manager.connection(), &mut next, path).await;
        }
        let next = Registration::new(root, next);
        if sent.as_ref() != Some(&next) {
            match bus
                .call_method(
                    Some(owner),
                    PATH,
                    Some(POLICY),
                    "Report",
                    &(
                        uid,
                        &next.report.apps,
                        &next.report.visible.iter().collect::<Vec<_>>(),
                    ),
                )
                .await
            {
                Ok(_) => sent = Some(next),
                Err(error) if !warned => {
                    tracing::warn!(%error,"could not report apps");
                    warned = true;
                }
                Err(_) => {}
            }
        }
        if !async { changes.recv().await.is_ok() }
            .or(async {
                if let Some(media) = &mut media {
                    media.changed().await
                } else {
                    std::future::pending().await
                }
            })
            .or(async {
                match rx.recv().await {
                    Ok(latest) => {
                        *scene = latest;
                        true
                    }
                    Err(_) => false,
                }
            })
            .await
        {
            return;
        }
        // One monotonic, non-waking timer per burst, never a polling loop.
        async_io::Timer::after(Duration::from_millis(60)).await;
    }
}

use zbus::proxy::SignalStream;
async fn subscribe(
    manager: &Proxy<'_>,
) -> zbus::Result<(SignalStream<'static>, SignalStream<'static>)> {
    let created = manager.receive_signal("UnitNew").await?;
    let removed = manager.receive_signal("UnitRemoved").await?;
    let _: () = manager.call("Subscribe", &()).await?;
    Ok((created, removed))
}

type Unit = (
    String,
    String,
    String,
    String,
    String,
    String,
    OwnedObjectPath,
    u32,
    String,
    OwnedObjectPath,
);

async fn scopes(manager: &Proxy<'_>, prefix: &str) -> zbus::Result<Apps> {
    let mut apps = Apps::new();
    let patterns = ["denial-*.scope", "app-flatpak-*.scope"];
    let states: &[&str] = &[];
    let units: Vec<Unit> = manager
        .call("ListUnitsByPatterns", &(states, &patterns[..]))
        .await?;
    let root = format!("/sys/fs/cgroup{prefix}");
    for (unit, description, ..) in units {
        if unit.starts_with("denial-") {
            // Description retains the exact desktop ID, unlike the escaped
            // unit name. This includes all early-descendant retry scopes.
            register(&mut apps, Path::new(&root), unit, description);
        } else if let Some(app) = snapshot::flatpak(&unit) {
            // Flatpak can delegate a sub-slice. Ask for its actual path.
            let path = control_path(manager, &unit).await?;
            if let Some(path) = snapshot::relative(&path, prefix)
                && Path::new(&root).join(&path).is_dir()
            {
                apps.insert(path, app);
            }
        }
    }
    Ok(apps)
}

fn register(apps: &mut Apps, root: &Path, unit: String, description: String) {
    if description.ends_with(".desktop") && root.join(&unit).is_dir() {
        apps.insert(unit, description);
    }
}

async fn control_path(manager: &Proxy<'_>, unit: &str) -> zbus::Result<String> {
    let path: OwnedObjectPath = manager.call("GetUnit", &(unit,)).await?;
    Proxy::new(
        manager.connection(),
        SYSTEMD,
        path,
        "org.freedesktop.systemd1.Scope",
    )
    .await?
    .get_property("ControlGroup")
    .await
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn replaced_directory_drops_the_cached_id_and_forces_a_new_report() {
        let root = std::env::temp_dir().join(format!("denial-reuse-{}", std::process::id()));
        let unit = "denial-reused.scope";
        let path = root.join(unit);
        std::fs::create_dir_all(&path).unwrap();
        let scan = || {
            Registration::new(
                &root,
                Report {
                    apps: Apps::from([(unit.into(), "Mail.desktop".into())]),
                    ..Report::default()
                },
            )
        };
        let old = scan();
        assert_eq!(old.live(&root), old.report.apps);
        // Keep the original directory allocated so its inode cannot be recycled.
        std::fs::rename(&path, root.join("retired")).unwrap();
        std::fs::create_dir(&path).unwrap();
        assert!(old.live(&root).is_empty());
        let new = scan();
        assert_eq!(old.report, new.report);
        assert_ne!(old, new);
        std::fs::remove_dir(path).unwrap();
        std::fs::remove_dir(root.join("retired")).unwrap();
        std::fs::remove_dir(root).unwrap();
    }

    #[test]
    fn running_scope_without_any_window_is_registered_in_background() {
        let root = std::env::temp_dir().join(format!("denial-netgate-{}", std::process::id()));
        let unit = "denial-datasaver-probe.scope";
        std::fs::create_dir_all(root.join(unit)).unwrap();
        let mut apps = Apps::new();
        register(
            &mut apps,
            &root,
            unit.into(),
            "DataSaverProbe.desktop".into(),
        );
        let report = snapshot::build(&Scene::default(), apps, |_| unreachable!());
        std::fs::remove_dir(root.join(unit)).unwrap();
        std::fs::remove_dir(root).unwrap();
        assert_eq!(report.apps[unit], "DataSaverProbe.desktop");
        assert!(report.visible.is_empty());
    }
}

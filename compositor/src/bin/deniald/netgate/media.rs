//! MPRIS players share the visible exception, including during screen lock.
use super::snapshot::{Report, desktop};
use futures_lite::{FutureExt, StreamExt};
use std::collections::{BTreeMap, HashMap};
use std::time::{Duration, Instant};
use zbus::{
    Connection, MatchRule, MessageStream, Proxy, fdo::DBusProxy, message::Type,
    zvariant::OwnedValue,
};

const ROOT: &str = "org.mpris.MediaPlayer2";
const PATH: &str = "/org/mpris/MediaPlayer2";
const PLAYER: &str = "org.mpris.MediaPlayer2.Player";
const STATUS: &str = "PlaybackStatus";
const HOLD: Duration = Duration::from_secs(10);

#[derive(Default)]
struct Player {
    desktop: Option<String>,
    playing: bool,
    until: Option<Instant>,
}

impl Player {
    fn update(&mut self, playing: bool, now: Instant) {
        if playing {
            self.until = None;
        } else if self.playing {
            self.until = Some(now + HOLD);
        }
        self.playing = playing;
    }

    fn include(&self, report: &mut Report, path: String, now: Instant) {
        let Some(id) = report.apps.get(&path).or(self.desktop.as_ref()).cloned() else {
            return;
        };
        report.apps.insert(path, id.clone());
        if self.playing || self.until.is_some_and(|end| now < end) {
            report.visible.insert(id);
        }
    }
}

pub(super) struct Media {
    owners: MessageStream,
    changes: MessageStream,
    players: BTreeMap<i32, Player>,
    dirty: bool,
}

impl Media {
    pub(super) async fn new(bus: &Connection) -> zbus::Result<Self> {
        let owners = MatchRule::builder()
            .msg_type(Type::Signal)
            .sender("org.freedesktop.DBus")?
            .interface("org.freedesktop.DBus")?
            .member("NameOwnerChanged")?
            .arg0ns(ROOT)?
            .build();
        let changes = MatchRule::builder()
            .msg_type(Type::Signal)
            .path(PATH)?
            .interface("org.freedesktop.DBus.Properties")?
            .member("PropertiesChanged")?
            .arg(0, PLAYER)?
            .build();
        Ok(Self {
            owners: MessageStream::for_match_rule(owners, bus, None).await?,
            changes: MessageStream::for_match_rule(changes, bus, None).await?,
            players: BTreeMap::new(),
            dirty: true,
        })
    }

    pub(super) async fn changed(&mut self) -> bool {
        let deadline = self.players.values().filter_map(|p| p.until).min();
        let expiry = async {
            if let Some(end) = deadline {
                async_io::Timer::at(end).await;
                false
            } else {
                std::future::pending().await
            }
        };
        let status = async {
            while let Some(Ok(msg)) = self.changes.next().await {
                type Change = (String, HashMap<String, OwnedValue>, Vec<String>);
                if let Ok((_, values, invalid)) = msg.body().deserialize::<Change>()
                    && (values.contains_key(STATUS) || invalid.iter().any(|v| v == STATUS))
                {
                    return true;
                }
            }
            std::future::pending().await
        };
        self.dirty = expiry
            .or(status)
            .or(async {
                if let Some(Ok(_)) = self.owners.next().await {
                    true
                } else {
                    std::future::pending().await
                }
            })
            .await;
        true
    }

    pub(super) async fn apply(
        &mut self,
        bus: &Connection,
        report: &mut Report,
        path: impl Fn(i32) -> Option<String>,
    ) {
        if std::mem::take(&mut self.dirty) {
            let _ = self.refresh(bus).await;
        }
        let now = Instant::now();
        for (&pid, player) in &mut self.players {
            player.until = player.until.filter(|end| *end > now);
            if let Some(group) = path(pid) {
                player.include(report, group, now);
            }
        }
    }

    // Read only on initial subscription, name changes or status signals. A
    // process can own several players; any one playing keeps it in front.
    async fn refresh(&mut self, bus: &Connection) -> zbus::Result<()> {
        let dbus = DBusProxy::new(bus).await?;
        let mut states = BTreeMap::new();
        for name in dbus.list_names().await? {
            if !name.as_str().starts_with("org.mpris.MediaPlayer2.") {
                continue;
            }
            let Ok(pid) = dbus
                .get_connection_unix_process_id(name.clone().into())
                .await
            else {
                continue;
            };
            let Ok(pid) = i32::try_from(pid) else {
                continue;
            };
            let proxy = Proxy::new(bus, name.clone(), PATH, PLAYER).await?;
            let playing = proxy
                .get_property::<String>(STATUS)
                .await
                .is_ok_and(|s| s == "Playing");
            let state = states.entry(pid).or_insert(false);
            *state |= playing;
            let player = self.players.entry(pid).or_default();
            if player.desktop.is_none() {
                player.desktop = Proxy::new(bus, name, PATH, ROOT)
                    .await?
                    .get_property::<String>("DesktopEntry")
                    .await
                    .ok()
                    .and_then(|s| desktop(&s));
            }
        }
        let now = Instant::now();
        self.players.retain(|pid, player| {
            let Some(&playing) = states.get(pid) else {
                return false;
            };
            player.update(playing, now);
            true
        });
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::netgate::snapshot::{Apps, Scene, build};
    #[test]
    fn locked_player_keeps_data_only_while_playing_or_in_track_gap() {
        let mut player = Player::default();
        let now = Instant::now();
        let visible = |p: &Player, at| {
            let mut report = build(
                &Scene::default(),
                Apps::from([("music.scope".into(), "music.desktop".into())]),
                |_| unreachable!(),
            );
            p.include(&mut report, "music.scope".into(), at);
            report.visible.contains("music.desktop")
        };
        assert!(!visible(&player, now));
        player.update(true, now);
        assert!(visible(&player, now));
        player.update(false, now);
        assert!(visible(&player, now + Duration::from_secs(9)));
        assert!(!visible(&player, now + HOLD));
    }
}

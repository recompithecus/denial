//! Whether a media player is playing, from MPRIS on the session bus.
//!
//! Every player publishes an `org.mpris.MediaPlayer2.*` name with a
//! `PlaybackStatus` at `/org/mpris/MediaPlayer2`. Denial follows the names as
//! they come and go and the status as each player changes it; a player plays
//! only while it says `Playing`, and one that leaves the bus stops counting.
//! `power.inhibitWhileMediaPlays` decides whether playback holds idling off.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use futures_lite::StreamExt;
use tracing::{debug, info, warn};
use zbus::connection::Builder as ConnectionBuilder;
use zbus::fdo::{DBusProxy, PropertiesProxy};
use zbus::message::Type;
use zbus::names::InterfaceName;
use zbus::zvariant::OwnedValue;
use zbus::{Connection, MatchRule, Message, MessageStream};

const NAMESPACE: &str = "org.mpris.MediaPlayer2";
const OBJECT_PATH: &str = "/org/mpris/MediaPlayer2";
const PLAYER_INTERFACE: &str = "org.mpris.MediaPlayer2.Player";
const PLAYBACK_STATUS: &str = "PlaybackStatus";
/// A player that does not answer is taken as not playing.
const CALL_TIMEOUT: Duration = Duration::from_secs(2);

type Publish = Arc<dyn Fn(bool) + Send + Sync>;

/// Process-lifetime handle: dropping it stops following the players.
pub(super) struct MediaPlayback {
    _worker: denial_platform::services::Task<()>,
}

impl MediaPlayback {
    /// Follows the players on the shared `denial-services` executor.
    /// `publish` receives whether any player plays, on every change.
    pub(super) fn start(publish: impl Fn(bool) + Send + Sync + 'static) -> std::io::Result<Self> {
        let publish: Publish = Arc::new(publish);
        let worker = denial_platform::services::spawn(async move {
            if let Err(error) = watch(publish).await {
                warn!(%error, "Denial stopped following media players");
            }
        })?;
        Ok(Self { _worker: worker })
    }
}

/// A signal about the players, as the bus sent it.
enum Event {
    /// `NameOwnerChanged` for a name under `org.mpris.MediaPlayer2`.
    Owner(Message),
    /// `PropertiesChanged` for `org.mpris.MediaPlayer2.Player`.
    Properties(Message),
}

/// `PropertiesChanged`: the interface, its changed values and the names of
/// those it invalidated.
type PropertiesChanged = (String, HashMap<String, OwnedValue>, Vec<String>);

async fn watch(publish: Publish) -> zbus::Result<()> {
    let connection = ConnectionBuilder::session()?
        .method_timeout(CALL_TIMEOUT)
        .build()
        .await?;
    // Listen before looking, so no player is missed in between.
    let owners = MatchRule::builder()
        .msg_type(Type::Signal)
        .sender("org.freedesktop.DBus")?
        .interface("org.freedesktop.DBus")?
        .member("NameOwnerChanged")?
        .arg0ns(NAMESPACE)?
        .build();
    let changes = MatchRule::builder()
        .msg_type(Type::Signal)
        .interface("org.freedesktop.DBus.Properties")?
        .member("PropertiesChanged")?
        .path(OBJECT_PATH)?
        .arg(0, PLAYER_INTERFACE)?
        .build();
    let owners = MessageStream::for_match_rule(owners, &connection, None).await?;
    let changes = MessageStream::for_match_rule(changes, &connection, None).await?;
    let mut events = owners
        .map(|message| message.map(Event::Owner))
        .or(changes.map(|message| message.map(Event::Properties)));

    let mut players = Players::default();
    let bus = DBusProxy::new(&connection).await?;
    for name in bus.list_names().await? {
        if !is_player(name.as_str()) {
            continue;
        }
        if let Ok(owner) = bus.get_name_owner(name.as_ref()).await {
            let playing = plays(&connection, name.as_str()).await;
            players.appeared(name.as_str(), owner.as_str(), playing);
        }
    }
    let mut published = false;
    loop {
        let playing = players.playing();
        if playing != std::mem::replace(&mut published, playing) {
            info!(playing, "media playback changed");
            publish(playing);
        }
        let Some(event) = events.next().await else {
            return Ok(());
        };
        follow(&connection, &mut players, event?).await;
    }
}

/// Applies one signal to `players`.
async fn follow(connection: &Connection, players: &mut Players, event: Event) {
    match event {
        Event::Owner(message) => {
            let Ok((name, _, owner)) = message.body().deserialize::<(String, String, String)>()
            else {
                return;
            };
            if !is_player(&name) {
                return;
            }
            if owner.is_empty() {
                players.left(&name);
            } else {
                let playing = plays(connection, &name).await;
                players.appeared(&name, &owner, playing);
            }
        }
        Event::Properties(message) => {
            let Some(owner) = message.header().sender().map(ToString::to_string) else {
                return;
            };
            let Ok((_, changed, invalidated)) = message.body().deserialize::<PropertiesChanged>()
            else {
                return;
            };
            if let Some(status) = changed.get(PLAYBACK_STATUS) {
                let playing = <&str>::try_from(status).is_ok_and(|status| status == "Playing");
                players.set_playing(&owner, playing);
            } else if invalidated.iter().any(|name| name == PLAYBACK_STATUS) {
                for name in players.names_of(&owner) {
                    let playing = plays(connection, &name).await;
                    players.appeared(&name, &owner, playing);
                }
            }
        }
    }
}

/// Whether `name` is a player's: `org.mpris.MediaPlayer2.` and its own part.
fn is_player(name: &str) -> bool {
    name.strip_prefix(NAMESPACE)
        .and_then(|rest| rest.strip_prefix('.'))
        .is_some_and(|rest| !rest.is_empty())
}

/// Asks the player at `name` whether it plays; one that cannot say does not.
async fn plays(connection: &Connection, name: &str) -> bool {
    let status = async {
        let properties = PropertiesProxy::builder(connection)
            .destination(name)?
            .path(OBJECT_PATH)?
            .build()
            .await?;
        let status = properties
            .get(
                InterfaceName::from_static_str_unchecked(PLAYER_INTERFACE),
                PLAYBACK_STATUS,
            )
            .await?;
        Ok::<_, zbus::Error>(String::try_from(status)?)
    }
    .await;
    match status {
        Ok(status) => status == "Playing",
        Err(error) => {
            debug!(%error, player = name, "could not read a player's playback status");
            false
        }
    }
}

/// The players on the bus by name, each with its owner's unique name and
/// whether it plays.
#[derive(Debug, Default)]
struct Players {
    players: HashMap<String, Player>,
}

#[derive(Debug)]
struct Player {
    owner: String,
    playing: bool,
}

impl Players {
    fn playing(&self) -> bool {
        self.players.values().any(|player| player.playing)
    }

    fn appeared(&mut self, name: &str, owner: &str, playing: bool) {
        self.players.insert(
            name.to_owned(),
            Player {
                owner: owner.to_owned(),
                playing,
            },
        );
    }

    fn left(&mut self, name: &str) {
        self.players.remove(name);
    }

    /// A status change from `owner`, which applies to each name it holds.
    fn set_playing(&mut self, owner: &str, playing: bool) {
        for player in self.players.values_mut() {
            if player.owner == owner {
                player.playing = playing;
            }
        }
    }

    fn names_of(&self, owner: &str) -> Vec<String> {
        self.players
            .iter()
            .filter(|(_, player)| player.owner == owner)
            .map(|(name, _)| name.clone())
            .collect()
    }
}

#[cfg(test)]
#[path = "media_playback/tests.rs"]
mod tests;

use super::*;
use std::sync::mpsc;
use std::time::Instant;

#[test]
fn only_player_names_count() {
    assert!(is_player("org.mpris.MediaPlayer2.mpv"));
    assert!(is_player("org.mpris.MediaPlayer2.firefox.instance_1_42"));
    assert!(!is_player("org.mpris.MediaPlayer2"));
    assert!(!is_player("org.mpris.MediaPlayer2."));
    assert!(!is_player("org.mpris.MediaPlayer2mpv"));
    assert!(!is_player("org.freedesktop.ScreenSaver"));
}

#[test]
fn any_playing_player_plays_until_it_pauses_or_leaves() {
    let mut players = Players::default();
    assert!(!players.playing());
    players.appeared("org.mpris.MediaPlayer2.mpv", ":1.1", false);
    players.appeared("org.mpris.MediaPlayer2.spotify", ":1.2", true);
    assert!(players.playing());
    // A status change from another owner leaves this one playing.
    players.set_playing(":1.1", false);
    assert!(players.playing());
    players.set_playing(":1.2", false);
    assert!(!players.playing());
    players.set_playing(":1.1", true);
    assert!(players.playing());
    players.left("org.mpris.MediaPlayer2.mpv");
    assert!(!players.playing());
    // A status from an owner with no player name changes nothing.
    players.set_playing(":1.9", true);
    assert!(!players.playing());
}

#[test]
fn a_status_change_applies_to_every_name_of_its_owner() {
    let mut players = Players::default();
    players.appeared("org.mpris.MediaPlayer2.chromium", ":1.4", false);
    players.appeared("org.mpris.MediaPlayer2.chromium.instance2", ":1.4", false);
    players.set_playing(":1.4", true);
    let mut names = players.names_of(":1.4");
    names.sort();
    assert_eq!(
        names,
        [
            "org.mpris.MediaPlayer2.chromium",
            "org.mpris.MediaPlayer2.chromium.instance2"
        ]
    );
    players.left("org.mpris.MediaPlayer2.chromium");
    assert!(players.playing());
    players.left("org.mpris.MediaPlayer2.chromium.instance2");
    assert!(!players.playing());
}

/// A player on the test bus: its status, served for `Get`.
struct TestPlayer {
    status: String,
}

#[zbus::interface(name = "org.mpris.MediaPlayer2.Player")]
impl TestPlayer {
    #[zbus(property)]
    fn playback_status(&self) -> String {
        self.status.clone()
    }
}

fn player(name: &str, status: &str) -> zbus::blocking::Connection {
    zbus::blocking::connection::Builder::session()
        .unwrap()
        .serve_at(
            OBJECT_PATH,
            TestPlayer {
                status: status.to_owned(),
            },
        )
        .unwrap()
        .name(name)
        .unwrap()
        .build()
        .unwrap()
}

/// Changes `player`'s status and says so, as MPRIS players do.
fn set_status(player: &zbus::blocking::Connection, status: &str) {
    player
        .object_server()
        .interface::<_, TestPlayer>(OBJECT_PATH)
        .unwrap()
        .get_mut()
        .status = status.to_owned();
    let changed = HashMap::from([(PLAYBACK_STATUS, zbus::zvariant::Value::from(status))]);
    player
        .emit_signal(
            None::<()>,
            OBJECT_PATH,
            "org.freedesktop.DBus.Properties",
            "PropertiesChanged",
            &(PLAYER_INTERFACE, changed, Vec::<&str>::new()),
        )
        .unwrap();
}

#[test]
fn private_bus_playback_follows_status_and_departures() {
    // compositor-test runs the bus services on a private session bus.
    if std::env::var_os("DENIAL_NOTIFICATION_TEST_BUS").is_none() {
        return;
    }
    // A player already playing when Denial starts counts at once.
    let music = player("org.mpris.MediaPlayer2.denialtest.music", "Playing");
    let (published, received) = mpsc::channel();
    let _watch = MediaPlayback::start(move |playing| {
        let _ = published.send(playing);
    })
    .unwrap();
    let next = || received.recv_timeout(Duration::from_secs(3)).unwrap();
    let quiet = || {
        let deadline = Instant::now() + Duration::from_millis(300);
        while let Some(left) = deadline.checked_duration_since(Instant::now()) {
            if let Ok(playing) = received.recv_timeout(left) {
                panic!("published {playing} with nothing changed");
            }
        }
    };
    assert!(next());

    set_status(&music, "Paused");
    assert!(!next());
    set_status(&music, "Stopped");
    quiet();
    set_status(&music, "Playing");
    assert!(next());

    // A second player that pauses leaves the first one playing.
    let video = player("org.mpris.MediaPlayer2.denialtest.video", "Paused");
    set_status(&video, "Playing");
    set_status(&video, "Paused");
    quiet();

    // A player that leaves the bus stops counting.
    drop(music);
    assert!(!next());
    set_status(&video, "Playing");
    assert!(next());
    drop(video);
    assert!(!next());

    // One that joins playing counts too.
    let radio = player("org.mpris.MediaPlayer2.denialtest.radio", "Playing");
    assert!(next());
    drop(radio);
    assert!(!next());
}

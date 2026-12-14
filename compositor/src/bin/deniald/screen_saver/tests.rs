use super::*;
use std::sync::mpsc;
use std::time::{Duration, Instant};

#[test]
fn cookies_are_distinct_and_never_zero() {
    let mut inhibits = Inhibits {
        last_cookie: u32::MAX - 1,
        ..Inhibits::default()
    };
    let first = inhibits.inhibit(":1.1").unwrap();
    let second = inhibits.inhibit(":1.1").unwrap();
    assert_eq!((first, second), (u32::MAX, 1));
    inhibits.last_cookie = 0;
    // A wrapped counter skips the cookies still held.
    assert_eq!(inhibits.inhibit(":1.1"), Some(2));
}

#[test]
fn only_the_holder_releases_a_cookie() {
    let mut inhibits = Inhibits::default();
    let cookie = inhibits.inhibit(":1.1").unwrap();
    assert!(!inhibits.uninhibit(":1.2", cookie));
    assert!(!inhibits.uninhibit(":1.1", cookie + 1));
    assert!(inhibits.held());
    assert!(inhibits.uninhibit(":1.1", cookie));
    assert!(!inhibits.held());
    assert!(!inhibits.uninhibit(":1.1", cookie));
}

#[test]
fn a_departing_client_releases_only_its_own_cookies() {
    let mut inhibits = Inhibits::default();
    inhibits.inhibit(":1.1").unwrap();
    inhibits.inhibit(":1.1").unwrap();
    let other = inhibits.inhibit(":1.2").unwrap();
    assert_eq!(inhibits.release_client(":1.1"), 2);
    assert_eq!(inhibits.release_client(":1.1"), 0);
    assert!(inhibits.held());
    assert!(inhibits.uninhibit(":1.2", other));
}

#[test]
fn inhibits_are_bounded() {
    let mut inhibits = Inhibits::default();
    for _ in 0..MAX_INHIBITS {
        assert!(inhibits.inhibit(":1.1").is_some());
    }
    assert_eq!(inhibits.inhibit(":1.2"), None);
    inhibits.release_client(":1.1");
    assert!(inhibits.inhibit(":1.2").is_some());
}

#[test]
fn only_changes_in_holding_are_published() {
    let (published, received) = mpsc::channel();
    let inhibits = SharedInhibits {
        inhibits: Arc::default(),
        publish: Arc::new(move |held| published.send(held).unwrap()),
    };
    let first = inhibits
        .update(|inhibits| inhibits.inhibit(":1.1"))
        .unwrap();
    let second = inhibits
        .update(|inhibits| inhibits.inhibit(":1.1"))
        .unwrap();
    inhibits.update(|inhibits| inhibits.uninhibit(":1.1", first));
    inhibits.update(|inhibits| inhibits.uninhibit(":1.1", second));
    inhibits.update(|inhibits| inhibits.uninhibit(":1.1", second));
    assert_eq!(received.try_iter().collect::<Vec<_>>(), [true, false]);
}

fn wait_for_owner(bus: &zbus::blocking::fdo::DBusProxy<'_>, owned: bool) {
    let deadline = Instant::now() + Duration::from_secs(3);
    while bus
        .name_has_owner(SERVICE_NAME.try_into().unwrap())
        .unwrap()
        != owned
    {
        assert!(
            Instant::now() < deadline,
            "{SERVICE_NAME} never became owned: {owned}"
        );
        std::thread::sleep(Duration::from_millis(20));
    }
}

fn inhibit(client: &zbus::blocking::Connection, path: &str) -> u32 {
    client
        .call_method(
            Some(SERVICE_NAME),
            path,
            Some(SERVICE_NAME),
            "Inhibit",
            &("test", "playing"),
        )
        .unwrap()
        .body()
        .deserialize()
        .unwrap()
}

#[test]
fn private_bus_inhibits_follow_cookies_and_clients_and_leave_an_owned_name() {
    // compositor-test runs the bus services on a private session bus.
    if std::env::var_os("DENIAL_NOTIFICATION_TEST_BUS").is_none() {
        return;
    }
    let observer = zbus::blocking::Connection::session().unwrap();
    let bus = zbus::blocking::fdo::DBusProxy::new(&observer).unwrap();

    // Another owner keeps the name: Denial does not replace or queue.
    let squatter = zbus::blocking::connection::Builder::session()
        .unwrap()
        .name(SERVICE_NAME)
        .unwrap()
        .build()
        .unwrap();
    let (published, received) = mpsc::channel();
    let declined = ScreenSaverService::start(move |held| {
        let _ = published.send(held);
    })
    .unwrap();
    std::thread::sleep(Duration::from_millis(600));
    assert_eq!(
        bus.get_name_owner(SERVICE_NAME.try_into().unwrap())
            .unwrap()
            .as_str(),
        squatter.unique_name().unwrap().as_str()
    );
    drop(declined);
    drop(squatter);
    wait_for_owner(&bus, false);
    assert!(received.try_recv().is_err());

    let (published, received) = mpsc::channel();
    let _service = ScreenSaverService::start(move |held| {
        let _ = published.send(held);
    })
    .unwrap();
    wait_for_owner(&bus, true);
    let held = || received.recv_timeout(Duration::from_secs(3)).unwrap();

    let player = zbus::blocking::Connection::session().unwrap();
    let cookie = inhibit(&player, OBJECT_PATHS[0]);
    assert!(held());
    let other = inhibit(&player, OBJECT_PATHS[1]);
    assert_ne!(cookie, other);
    for cookie in [cookie, other] {
        player
            .call_method(
                Some(SERVICE_NAME),
                OBJECT_PATHS[0],
                Some(SERVICE_NAME),
                "UnInhibit",
                &(cookie,),
            )
            .unwrap();
    }
    assert!(!held());

    // A game that exits without UnInhibit releases its cookie.
    let game = zbus::blocking::Connection::session().unwrap();
    inhibit(&game, OBJECT_PATHS[1]);
    assert!(held());
    drop(game);
    assert!(!held());
}

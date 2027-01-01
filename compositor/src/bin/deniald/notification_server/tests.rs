use super::*;
use zbus::zvariant::Value;

fn notification(urgency: u8, expire_timeout_ms: i32) -> Notification {
    let hints = HashMap::from([("urgency".to_owned(), OwnedValue::from(urgency))]);
    normalize_notification(
        String::new(),
        "app".into(),
        String::new(),
        "summary".into(),
        "body".into(),
        Vec::new(),
        &hints,
        expire_timeout_ms,
    )
}

/// An ordinary new notification, for the tests of what follows them.
pub(crate) fn test_notification() -> Notification {
    notification(1, -1)
}

fn transient(urgency: u8, expire_timeout_ms: i32) -> Notification {
    Notification {
        transient: true,
        ..notification(urgency, expire_timeout_ms)
    }
}

#[test]
fn ordinary_notifications_never_expire() {
    let now = Instant::now();
    let later = now + Duration::from_secs(3600);
    for (urgency, timeout) in [(0, -1), (1, -1), (1, 2000), (2, -1)] {
        let mut store = NotificationStore::default();
        store.notify(0, notification(urgency, timeout), None, now);
        assert_eq!(store.next_deadline(), None);
        assert!(store.expire_due(later).is_empty());
    }
}

#[test]
fn transient_notifications_expire_as_expired() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (low, _) = store.notify(0, transient(0, -1), None, now);
    let (explicit, _) = store.notify(0, transient(1, 1500), None, now);
    assert_eq!(
        store.next_deadline(),
        Some(now + Duration::from_millis(1500))
    );

    let expired = store.expire_due(now + LOW_DEFAULT_TIMEOUT);
    assert_eq!(
        expired,
        [
            NotificationEvent::closed(low, 1),
            NotificationEvent::closed(explicit, 1),
        ]
    );
}

#[test]
fn transient_notifications_that_must_stay_never_expire() {
    let now = Instant::now();
    for notification in [
        transient(2, -1),
        transient(1, 0),
        Notification {
            resident: true,
            ..transient(1, 1000)
        },
    ] {
        let mut store = NotificationStore::default();
        store.notify(0, notification, None, now);
        assert_eq!(store.next_deadline(), None);
    }
}

#[test]
fn replacing_keeps_the_id_without_a_deadline() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (id, _) = store.notify(0, notification(1, -1), None, now);
    let (replaced, events) = store.notify(id, notification(1, -1), None, now);
    assert_eq!(replaced, id);
    assert_eq!(events[0].kind, NotificationEventKind::Replaced);
    assert_eq!(store.next_deadline(), None);
}

#[test]
fn updates_alert_only_when_their_content_changes() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (id, events) = store.notify(0, notification(1, -1), None, now);
    assert!(events[0].notification.as_ref().unwrap().alert);

    let progress = Notification {
        progress: 40,
        has_progress: true,
        ..notification(1, -1)
    };
    let (_, events) = store.notify(id, progress, None, now);
    assert!(!events[0].notification.as_ref().unwrap().alert);

    let reworded = Notification {
        body: "new body".into(),
        ..notification(1, -1)
    };
    let (_, events) = store.notify(id, reworded, None, now);
    assert!(events[0].notification.as_ref().unwrap().alert);
}

#[test]
fn the_sender_can_decide_whether_a_post_alerts() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (id, events) = store.notify(0, notification(1, -1), Some(false), now);
    assert!(!events[0].notification.as_ref().unwrap().alert);
    let (_, events) = store.notify(id, notification(1, -1), Some(true), now);
    assert!(events[0].notification.as_ref().unwrap().alert);
}

#[test]
fn replays_are_quiet_and_oldest_first() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (first, _) = store.notify(0, notification(1, -1), None, now);
    let (second, _) = store.notify(0, notification(1, -1), None, now);
    let replay = store.replay();
    assert_eq!(
        replay
            .iter()
            .map(|event| (event.kind, event.notification_id))
            .collect::<Vec<_>>(),
        [
            (NotificationEventKind::Added, first),
            (NotificationEventKind::Added, second),
        ]
    );
    assert!(
        replay
            .iter()
            .all(|event| !event.notification.as_ref().unwrap().alert)
    );
}

fn hinted(app_name: &str, hints: Vec<(&str, OwnedValue)>) -> Notification {
    let hints = hints
        .into_iter()
        .map(|(key, value)| (key.to_owned(), value))
        .collect();
    normalize_notification(
        ":1.7".into(),
        app_name.into(),
        String::new(),
        "summary".into(),
        "body".into(),
        Vec::new(),
        &hints,
        -1,
    )
}

#[test]
fn groups_stay_inside_their_app() {
    assert_eq!(hinted("Mail", Vec::new()).group_key, "Mail");
    assert_eq!(hinted("", Vec::new()).group_key, ":1.7");
    let entry = || OwnedValue::try_from(Value::from("org.example.Chat")).unwrap();
    assert_eq!(
        hinted("Chat", vec![("desktop-entry", entry())]).group_key,
        "org.example.Chat"
    );
    let conversation = hinted(
        "Chat",
        vec![
            ("desktop-entry", entry()),
            (
                "x-denial-group",
                OwnedValue::try_from(Value::from("ana")).unwrap(),
            ),
            ("x-denial-group-summary", OwnedValue::from(true)),
        ],
    );
    assert_eq!(conversation.group_key, "org.example.Chat\nana");
    assert!(conversation.group_summary);
}

#[test]
fn time_comes_from_the_sender_or_arrival() {
    let sent = hinted(
        "Chat",
        vec![("x-denial-time", OwnedValue::from(1_700_000_000_000_i64))],
    );
    assert_eq!(sent.time_ms, 1_700_000_000_000);
    assert!(hinted("Chat", Vec::new()).time_ms > 1_700_000_000_000);
}

#[test]
fn only_the_latest_messages_are_kept() {
    let messages = (0..7)
        .map(|index| (format!("sender {index}"), format!("text {index}")))
        .collect::<Vec<_>>();
    let chat = hinted(
        "Chat",
        vec![(
            "x-denial-messages",
            OwnedValue::try_from(Value::from(messages)).unwrap(),
        )],
    );
    let texts = chat
        .messages
        .iter()
        .map(|message| message.text.as_str())
        .collect::<Vec<_>>();
    assert_eq!(texts, ["text 2", "text 3", "text 4", "text 5", "text 6"]);
    assert_eq!(chat.messages[0].sender, "sender 2");
}

#[test]
fn actions_leave_notifications_the_user_cannot_clear() {
    let mut store = NotificationStore::default();
    for clearable in [true, false] {
        let hints = HashMap::from([("x-denial-clearable".to_owned(), OwnedValue::from(clearable))]);
        let notification = normalize_notification(
            String::new(),
            "app".into(),
            String::new(),
            "summary".into(),
            "body".into(),
            vec!["default".into(), "Open".into()],
            &hints,
            -1,
        );
        assert_eq!(notification.clearable, clearable);
        let (id, _) = store.notify(0, notification, None, Instant::now());
        assert!(matches!(
            store.begin_action(id, "default"),
            ActionDecision::Invoke { resident } if resident != clearable
        ));
    }
}

/// Notifications as an app sees them, on the private bus that
/// `tools/denial-pc compositor-test` makes.
struct App {
    connection: Connection,
    signals: zbus::proxy::SignalStream<'static>,
}

impl App {
    async fn start() -> Self {
        let connection = Connection::session().await.unwrap();
        let signals = Self::proxy(&connection)
            .await
            .receive_all_signals()
            .await
            .unwrap();
        Self {
            connection,
            signals,
        }
    }

    async fn proxy(connection: &Connection) -> zbus::Proxy<'static> {
        zbus::Proxy::new(connection, SERVICE_NAME, OBJECT_PATH, INTERFACE_NAME)
            .await
            .unwrap()
    }

    async fn notify(&self, action: &str, resident: bool) -> u32 {
        self.post(0, action, resident).await
    }

    /// The same notification once more, as an app does that has restarted.
    async fn update(&self, id: u32) -> u32 {
        self.post(id, INLINE_REPLY, true).await
    }

    async fn post(&self, id: u32, action: &str, resident: bool) -> u32 {
        let hints = HashMap::from([("resident", Value::from(resident))]);
        let actions = vec![action, "Reply"];
        let notification = ("app", id, "", "Ann", "Hi", actions, hints, -1i32);
        let proxy = Self::proxy(&self.connection).await;
        proxy.call("Notify", &notification).await.unwrap()
    }

    /// The next signal: its name, the notification, and its words or reason.
    async fn hears(&mut self) -> (String, u32, String) {
        use futures_lite::StreamExt;
        let late = async {
            async_io::Timer::after(Duration::from_secs(20)).await;
            panic!("no signal came");
        };
        let signal = future::race(self.signals.next(), late).await.unwrap();
        let name = signal.header().member().unwrap().to_string();
        let body = signal.body();
        let (id, rest) = match body.deserialize::<(u32, String)>() {
            Ok(words) => words,
            Err(_) => {
                let (id, reason) = body.deserialize::<(u32, u32)>().unwrap();
                (id, reason.to_string())
            }
        };
        (name, id, rest)
    }
}

/// What the shell hears of: the kind, the notification, how many replies its
/// app has taken.
type Shown = (NotificationEventKind, u32, Option<u32>);

fn with_server(test: impl AsyncFnOnce(&NotificationServer, async_channel::Receiver<Shown>)) {
    if std::env::var_os("DENIAL_NOTIFICATION_TEST_BUS").is_none() {
        return;
    }
    // The bus has room for one server at a time.
    static ONE: std::sync::Mutex<()> = std::sync::Mutex::new(());
    let _one = ONE.lock().unwrap_or_else(|failed| failed.into_inner());
    let (tell, shown) = async_channel::unbounded();
    let server = NotificationServer::start(move |event, _: &AtomicBool| {
        let answered = event.notification.map(|notification| {
            assert!(event.kind == NotificationEventKind::Added || !notification.alert);
            notification.answered
        });
        let _ = tell.try_send((event.kind, event.notification_id, answered));
    })
    .unwrap();
    async_io::block_on(test(&server, shown));
}

fn replied(id: u32, words: &str) -> (String, u32, String) {
    ("NotificationReplied".into(), id, words.into())
}

fn closed(id: u32, reason: u32) -> (String, u32, String) {
    ("NotificationClosed".into(), id, reason.to_string())
}

#[test]
fn a_reply_reaches_its_app_and_closes_like_an_action() {
    use NotificationEventKind::{Added, Closed, Replaced};
    with_server(async |server, shown| {
        let mut app = App::start().await;
        let proxy = App::proxy(&app.connection).await;
        let can: Vec<String> = proxy.call("GetCapabilities", &()).await.unwrap();
        assert!(can.iter().any(|capability| capability == INLINE_REPLY));

        // One without the action takes no words.
        let other = app.notify("done", false).await;
        let id = app.notify(INLINE_REPLY, false).await;
        assert!(server.reply(other, "Not for you".into()));
        assert!(server.reply(id, "On my way".into()));
        assert_eq!(app.hears().await, replied(id, "On my way"));
        // This app leaves the rest to the server, as KDE's do.
        assert_eq!(app.hears().await, closed(id, 2));

        // One that stays shows once more, quietly, and takes the next.
        let stays = app.notify(INLINE_REPLY, true).await;
        for (taken, words) in ["One", "Two"].into_iter().enumerate() {
            let taken = Some(taken as u32);
            while !matches!(shown.recv().await.unwrap(), (_, id, n) if id == stays && n == taken) {}
            assert!(server.reply(stays, words.into()));
            assert_eq!(app.hears().await, replied(stays, words));
        }
        assert_eq!(shown.recv().await.unwrap(), (Replaced, stays, Some(2)));

        // An app that updates it has the words.
        assert!(server.reply(stays, "Three".into()));
        assert_eq!(app.hears().await, replied(stays, "Three"));
        assert_eq!(app.update(stays).await, stays);
        assert_eq!(shown.recv().await.unwrap(), (Replaced, stays, Some(3)));
        assert_eq!(app.update(stays).await, stays);
        assert_eq!(shown.recv().await.unwrap(), (Replaced, stays, Some(3)));

        // An app that closes it itself is not closed a second time.
        let own = app.notify(INLINE_REPLY, false).await;
        assert!(server.reply(own, "Four".into()));
        assert_eq!(app.hears().await, replied(own, "Four"));
        let _: () = proxy.call("CloseNotification", &(own,)).await.unwrap();
        assert_eq!(app.hears().await, closed(own, 3));
        async_io::Timer::after(REPLY_GRACE + Duration::from_secs(1)).await;
        let rest = std::iter::from_fn(|| shown.try_recv().ok()).collect::<Vec<_>>();
        assert_eq!(rest, [(Added, own, Some(0)), (Closed, own, None)]);
    });
}

/// The user's words are safe with the shell for as long as the notification
/// stands, so it stands until somebody has them.
#[test]
fn a_reply_that_nobody_takes_closes_nothing() {
    with_server(async |server, shown| {
        let app = App::start().await;
        let id = app.notify(INLINE_REPLY, false).await;
        assert_eq!(shown.recv().await.unwrap().1, id);
        drop(app);
        let mut others = App::start().await;
        async_io::Timer::after(Duration::from_millis(200)).await;
        // Its app is gone.
        assert!(server.reply(id, "On my way".into()));
        // This one dies with the words in hand.
        let app = App::start().await;
        let next = app.notify(INLINE_REPLY, false).await;
        assert_eq!(shown.recv().await.unwrap().1, next);
        assert!(server.reply(next, "On my way".into()));
        assert_eq!(others.hears().await, replied(next, "On my way"));
        drop(app);
        async_io::Timer::after(REPLY_GRACE + Duration::from_secs(1)).await;
        assert!(shown.try_recv().is_err(), "both still stand");
        // The app is back and shows both again. That it does so says nothing
        // about words that the one before it had.
        let app = App::start().await;
        for id in [id, next] {
            assert_eq!(app.update(id).await, id);
            let replaced = NotificationEventKind::Replaced;
            assert_eq!(shown.recv().await.unwrap(), (replaced, id, Some(0)));
        }
    });
}

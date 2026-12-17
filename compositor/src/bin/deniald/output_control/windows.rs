use super::*;
use crate::cpu_scheduling::{self, Clamp};

#[derive(Debug, Serialize)]
pub(crate) struct WindowInfo {
    pub id: String,
    pub pid: Option<i32>,
    pub app_id: String,
    pub title: String,
    pub output: Option<String>,
    pub focused: bool,
    pub fullscreen: bool,
    pub minimized: bool,
    pub paused: bool,
}

#[derive(Debug, Serialize)]
struct Inhibitor {
    pid: Option<i32>,
    window: Option<String>,
    why: &'static str,
}

#[derive(Debug)]
pub(crate) struct Snapshot {
    windows: Vec<WindowInfo>,
    idle_inhibitors: Vec<Inhibitor>,
    portal: bool,
    game: Option<Game>,
}

pub(crate) struct CurrentGame {
    pub window_id: u64,
    pub scheduler_key: u64,
}

#[derive(Debug)]
struct Game {
    window: String,
    pid: Option<i32>,
    floors: mpsc::Receiver<Vec<Clamp>>,
}

impl Snapshot {
    pub(crate) fn new(
        windows: Vec<WindowInfo>,
        active: impl Iterator<Item = u64>,
        portal: bool,
        power_off_disabled: bool,
        game: Option<CurrentGame>,
    ) -> Self {
        let find = |id: u64| {
            let id = id.to_string();
            windows.iter().find(|window| window.id == id)
        };
        let mut idle_inhibitors: Vec<_> = active
            .filter_map(find)
            .map(|owner| Inhibitor {
                pid: owner.pid,
                window: Some(owner.id.clone()),
                why: "wayland",
            })
            .collect();
        if power_off_disabled {
            idle_inhibitors.push(Inhibitor {
                pid: None,
                window: None,
                why: "caffeine",
            });
        }
        let game = game.and_then(|current| {
            let window =
                find(current.window_id).filter(|window| window.focused && window.fullscreen)?;
            Some(Game {
                window: window.id.clone(),
                pid: window.pid,
                floors: cpu_scheduling::read_game_floors(current.scheduler_key),
            })
        });
        Self {
            windows,
            idle_inhibitors,
            portal,
            game,
        }
    }

    fn result(mut self, portal_pids: Vec<u32>) -> Value {
        if self.portal {
            let owners = if portal_pids.is_empty() {
                vec![0]
            } else {
                portal_pids
            };
            self.idle_inhibitors
                .extend(owners.into_iter().map(|pid| Inhibitor {
                    pid: i32::try_from(pid).ok().filter(|pid| *pid > 0),
                    window: None,
                    why: "portal",
                }));
        }
        let game = self.game.map(
            |Game {
                 window,
                 pid,
                 floors: receiver,
             }| {
                let mut clamps = receiver
                    .recv_timeout(Duration::from_millis(100))
                    .unwrap_or_default();
                clamps.sort_unstable_by_key(|c| c.thread);
                let floors: Vec<_> = clamps
                    .iter()
                    .map(|c| json!({"tid":c.thread,"util_min":c.floor}))
                    .collect();
                json!({"window":window,"pid":pid,"floors":floors})
            },
        );
        json!({"windows":self.windows,"idle_inhibitors":self.idle_inhibitors,"game":game})
    }
}

// Called only by a socket worker. Older portals expose the aggregate bit
// alone; preserve that fact even if individual owners are unavailable.
fn portal_owners() -> zbus::Result<Vec<u32>> {
    let connection = zbus::blocking::connection::Builder::session()?
        .method_timeout(Duration::from_millis(250))
        .build()?;
    connection
        .call_method(
            Some("org.freedesktop.impl.portal.desktop.denial"),
            "/org/freedesktop/portal/desktop",
            Some("org.denialwm.IdleOwners"),
            "List",
            &(),
        )?
        .body()
        .deserialize()
}

pub(super) fn response(request: RequestEnvelope, events: &SyncSender<ControlEvent>) -> Value {
    let id = request.id;
    if !request.params.is_null()
        && !request
            .params
            .as_object()
            .is_some_and(|params| params.is_empty())
    {
        return error_response(
            Some(id),
            "invalid_params",
            "windows.get takes no parameters",
        );
    }
    let (reply, receiver) = mpsc::sync_channel(1);
    if events.try_send(ControlEvent::Windows(reply)).is_err() {
        return error_response(
            Some(id),
            "unavailable",
            "the compositor control queue is unavailable",
        );
    }
    match receiver.recv_timeout(CLIENT_IO_TIMEOUT) {
        Ok(snapshot) => {
            let owners = if snapshot.portal {
                portal_owners().unwrap_or_default()
            } else {
                Vec::new()
            };
            success_response(id, snapshot.result(owners))
        }
        Err(mpsc::RecvTimeoutError::Timeout) => {
            error_response(Some(id), "timeout", "window snapshot timed out")
        }
        Err(_) => error_response(Some(id), "unavailable", "Wayland is unavailable"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn window() -> WindowInfo {
        WindowInfo {
            id: "17".into(),
            pid: Some(42),
            title: "Game\nname".into(),
            app_id: "org.game".into(),
            output: Some("DSI-1".into()),
            focused: true,
            fullscreen: true,
            minimized: false,
            paused: false,
        }
    }

    #[test]
    fn maps_owners_and_thread_floors_to_stable_ids() {
        let mut snapshot = Snapshot::new(
            vec![window()],
            [17].into_iter(),
            true,
            true,
            Some(CurrentGame {
                window_id: 17,
                scheduler_key: 3,
            }),
        );
        let (sender, receiver) = mpsc::channel();
        sender
            .send(vec![Clamp {
                thread: 55,
                floor: 512,
                ceiling: 1024,
            }])
            .unwrap();
        snapshot.game.as_mut().unwrap().floors = receiver;
        assert_eq!(
            snapshot.result(vec![73, 0]),
            json!({
                "windows":[{"id":"17","pid":42,"app_id":"org.game","title":"Game\nname","output":"DSI-1","focused":true,"fullscreen":true,"minimized":false,"paused":false}],
                "idle_inhibitors":[{"window":"17","pid":42,"why":"wayland"},{"window":null,"pid":null,"why":"caffeine"},{"window":null,"pid":73,"why":"portal"},{"window":null,"pid":null,"why":"portal"}],
                "game":{"window":"17","pid":42,"floors":[{"tid":55,"util_min":512}]}
            })
        );
    }

    #[test]
    fn paused_window_is_not_a_stale_game() {
        let mut paused = window();
        paused.focused = false;
        paused.minimized = true;
        paused.paused = true;
        let result = Snapshot::new(
            vec![paused],
            std::iter::empty(),
            false,
            false,
            Some(CurrentGame {
                window_id: 17,
                scheduler_key: 3,
            }),
        )
        .result(vec![]);
        assert_eq!(result["game"], Value::Null);
        assert_eq!(result["windows"][0]["paused"], true);
    }

    #[test]
    fn windows_request_round_trips_through_control_socket() {
        let (events, queue) = sync_channel(1);
        let publisher = OutputControlPublisher::with_settings(
            OutputControlState {
                capabilities: Default::default(),
                primary_output: None,
                outputs: vec![],
                pending_confirmation: None,
            },
            1,
            "{}".into(),
        );
        for invalid in [false, true] {
            let (mut client, server) = UnixStream::pair().unwrap();
            let params = if invalid {
                json!({"close":"17"})
            } else {
                Value::Null
            };
            writeln!(
                client,
                "{}",
                json!({"version":1,"id":7,"method":"windows.get","params":params})
            )
            .unwrap();
            let worker = {
                let events = events.clone();
                let publisher = publisher.clone();
                thread::spawn(move || {
                    handle_connection(server, &publisher, &events, &AtomicBool::new(false))
                })
            };
            if !invalid {
                let ControlEvent::Windows(reply) = queue.recv().unwrap() else {
                    panic!("not windows")
                };
                reply
                    .send(Snapshot::new(
                        vec![],
                        std::iter::empty(),
                        false,
                        false,
                        None,
                    ))
                    .unwrap();
            }
            worker.join().unwrap().unwrap();
            let response: Value = serde_json::from_reader(client).unwrap();
            if invalid {
                assert_eq!(response["error"]["code"], "invalid_params");
            } else {
                assert_eq!(
                    response,
                    json!({"version":1,"id":7,"ok":true,"result":{"windows":[],"idle_inhibitors":[],"game":null}})
                );
            }
        }
    }
}

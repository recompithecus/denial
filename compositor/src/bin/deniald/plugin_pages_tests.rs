use super::*;
use std::sync::mpsc;

const REQUEST_ID: &str = "0b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e";

fn press_of(params: Value) -> Option<PluginPagePress> {
    serde_json::from_value::<PluginPagePress>(params)
        .ok()
        .filter(PluginPagePress::valid)
}

fn params(change: impl FnOnce(&mut Value)) -> Value {
    let mut params = json!({
        "page": "denial_quota.settings",
        "row": "claude/work@example.com/refill",
        "action": "refill",
        "requestId": REQUEST_ID,
    });
    change(&mut params);
    params
}

#[test]
fn a_press_names_a_page_a_row_a_button_and_one_request() {
    let press = press_of(params(|_| {})).unwrap();
    assert_eq!(press.page, "denial_quota.settings");
    assert_eq!(press.row, "claude/work@example.com/refill");
    assert_eq!(press.action, "refill");
    assert_eq!(press.request_id, REQUEST_ID);

    for field in ["page", "row", "action", "requestId"] {
        assert!(press_of(params(|params| params[field] = json!(""))).is_none());
        assert!(press_of(params(|params| params[field] = json!("a\nb"))).is_none());
        assert!(
            press_of(params(|params| {
                params.as_object_mut().unwrap().remove(field);
            }))
            .is_none()
        );
    }
    assert!(press_of(params(|params| params["count"] = json!(2))).is_none());
}

#[test]
fn only_a_whole_press_reaches_the_compositor() {
    // No room in the queue: what gets that far is answered with "busy".
    let (events, _queue) = channel::sync_channel(0);
    let code = |params| act(7, params, &events)["error"]["code"].clone();
    assert_eq!(code(params(|_| {})), "busy");
    assert_eq!(
        code(params(|params| params["row"] = json!(""))),
        "invalid_params"
    );
    assert_eq!(code(json!({"page": "a"})), "invalid_params");
    assert_eq!(code(json!(null)), "invalid_params");
}

#[test]
fn a_request_id_is_a_lowercase_uuid_v4() {
    for bad in [
        "0B8C7D0E-6A1F-4C2B-9D3E-1F2A3B4C5D6E",
        "0b8c7d0e-6a1f-1c2b-9d3e-1f2a3b4c5d6e",
        "0b8c7d0e-6a1f-4c2b-7d3e-1f2a3b4c5d6e",
        "0b8c7d0e6a1f4c2b9d3e1f2a3b4c5d6e",
        "7",
    ] {
        assert!(press_of(params(|params| params["requestId"] = json!(bad))).is_none());
    }
}

#[test]
fn the_answer_reaches_the_press_it_belongs_to_once() {
    let mut presses = PluginPagePresses::default();
    let now = Instant::now();
    let (first, first_result) = mpsc::sync_channel(1);
    let (second, second_result) = mpsc::sync_channel(1);
    let first = presses.wait(first, now).unwrap();
    let second = presses.wait(second, now).unwrap();
    assert_ne!(first, second);

    let answer = PluginPageAnswer {
        request_id: second,
        outcome: PluginPageOutcome::Refused,
        message: "Codex won't take a refill yet.".into(),
    };
    presses.answer(answer.clone());
    assert_eq!(
        second_result.try_recv().unwrap().unwrap(),
        json!({"result": "refused", "message": "Codex won't take a refill yet."})
    );
    assert!(first_result.try_recv().is_err());
    presses.answer(answer);
    assert_eq!(presses.waiting.len(), 1);

    for (outcome, name) in [
        (PluginPageOutcome::Done, "done"),
        (PluginPageOutcome::Uncertain, "uncertain"),
    ] {
        let answer = PluginPageAnswer {
            request_id: first,
            outcome,
            message: String::new(),
        };
        assert_eq!(answer_json(&answer), json!({"result": name, "message": ""}));
    }
}

#[test]
fn a_restarted_shell_leaves_no_press_waiting() {
    let mut presses = PluginPagePresses::default();
    let (reply, result) = mpsc::sync_channel(1);
    presses.wait(reply, Instant::now()).unwrap();
    presses.abandon();
    assert_eq!(result.try_recv().unwrap().unwrap_err().code, "unavailable");
    assert!(presses.waiting.is_empty());
}

#[test]
fn presses_nobody_waits_for_make_room() {
    let mut presses = PluginPagePresses::default();
    let now = Instant::now();
    let reply = || mpsc::sync_channel(1).0;
    for _ in 0..MAX_WAITING {
        presses.wait(reply(), now).unwrap();
    }
    assert!(presses.wait(reply(), now).is_err());
    assert!(presses.wait(reply(), now + FORGET_AFTER).is_ok());
    assert_eq!(presses.waiting.len(), 1);
}

#[test]
fn a_press_needs_an_unlocked_session_and_a_page_that_runs() {
    let press = press_of(params(|_| {})).unwrap();
    let pages = [json!({"id": "denial_quota.settings", "title": "Quota", "rows": []})];
    assert!(refusal(&press, &pages, false).is_none());
    assert_eq!(refusal(&press, &pages, true).unwrap().code, "locked");
    assert_eq!(refusal(&press, &[], false).unwrap().code, "not_found");
}

#[test]
fn the_shell_hears_of_reads_at_most_every_five_seconds() {
    let mut presses = PluginPagePresses::default();
    let now = Instant::now();
    assert!(presses.read_notice_due(now));
    assert!(!presses.read_notice_due(now + Duration::from_secs(2)));
    assert!(presses.read_notice_due(now + Duration::from_secs(5)));
    presses.abandon();
    assert!(presses.read_notice_due(now + Duration::from_secs(6)));
}

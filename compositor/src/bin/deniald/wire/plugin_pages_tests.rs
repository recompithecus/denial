use super::super::tests::bridge;
use super::*;

fn answer(request_id: u64, outcome: fb::PluginPageOutcome, message: &str) -> Vec<u8> {
    let mut builder = FlatBufferBuilder::new();
    let message = builder.create_string(message);
    let response = fb::PluginPageResponse::create(
        &mut builder,
        &fb::PluginPageResponseArgs {
            outcome,
            message: Some(message),
        },
    );
    let envelope = fb::Envelope::create(
        &mut builder,
        &fb::EnvelopeArgs {
            protocol_version: PROTOCOL_VERSION,
            sequence: 1,
            request_id,
            payload_type: fb::Payload::PluginPageResponse,
            payload: Some(response.as_union_value()),
        },
    );
    fb::finish_envelope_buffer(&mut builder, envelope);
    builder.finished_data().to_vec()
}

#[test]
fn a_press_and_a_read_reach_the_shell_as_sent() {
    let mut bridge = bridge();
    let press = PluginPagePress {
        page: "denial_quota.settings".into(),
        row: "codex/team@example.com/refill".into(),
        action: "refill".into(),
        request_id: "0b8c7d0e-6a1f-4c2b-9d3e-1f2a3b4c5d6e".into(),
    };
    assert!(bridge.encode_plugin_page_press(0, &press).is_err());
    let bytes = bridge.encode_plugin_page_press(7, &press).unwrap();
    let envelope = fb::root_as_envelope(bytes).unwrap();
    assert_eq!(envelope.request_id(), 7);
    let request = envelope.payload_as_plugin_page_request().unwrap();
    assert_eq!(request.kind(), fb::PluginPageRequestKind::Act);
    assert_eq!(request.page(), Some(press.page.as_str()));
    assert_eq!(request.row(), Some(press.row.as_str()));
    assert_eq!(request.action(), Some("refill"));
    assert_eq!(request.press_id(), Some(press.request_id.as_str()));

    let envelope = fb::root_as_envelope(bridge.encode_plugin_pages_read().unwrap()).unwrap();
    assert_eq!(envelope.request_id(), 0);
    let request = envelope.payload_as_plugin_page_request().unwrap();
    assert_eq!(request.kind(), fb::PluginPageRequestKind::Read);
    assert_eq!(request.page(), None);
}

#[test]
fn an_answer_keeps_its_request_and_its_words() {
    let mut bridge = bridge();
    for (id, sent, outcome) in [
        (3, fb::PluginPageOutcome::Done, PluginPageOutcome::Done),
        (
            4,
            fb::PluginPageOutcome::Refused,
            PluginPageOutcome::Refused,
        ),
        (
            5,
            fb::PluginPageOutcome::Uncertain,
            PluginPageOutcome::Uncertain,
        ),
    ] {
        bridge.handle(&answer(id, sent, "Said.")).unwrap();
        assert_eq!(
            bridge.take_plugin_page_answer(),
            Some(PluginPageAnswer {
                request_id: id,
                outcome,
                message: "Said.".into()
            })
        );
    }
    assert_eq!(bridge.take_plugin_page_answer(), None);
}

#[test]
fn an_answer_to_nothing_or_past_the_limits_is_refused() {
    let mut bridge = bridge();
    let done = fb::PluginPageOutcome::Done;
    assert!(bridge.handle(&answer(0, done, "")).is_err());
    assert!(
        bridge
            .handle(&answer(1, fb::PluginPageOutcome(9), ""))
            .is_err()
    );
    let long = "a".repeat(MAX_ANSWER_BYTES + 1);
    assert!(bridge.handle(&answer(1, done, &long)).is_err());
    for id in 1..=MAX_PENDING_ANSWERS as u64 {
        bridge.handle(&answer(id, done, "")).unwrap();
    }
    assert!(bridge.handle(&answer(99, done, "")).is_err());
}

use super::*;

#[test]
fn the_overrun_report_tells_a_running_thread_from_a_sleeping_one() {
    assert!(thread_is_runnable(current_tid()));
    let (sender, receiver) = std::sync::mpsc::channel();
    let (stop, stopped) = std::sync::mpsc::channel::<()>();
    let sleeper = std::thread::spawn(move || {
        sender.send(current_tid()).unwrap();
        stopped.recv().unwrap();
    });
    let tid = receiver.recv().unwrap();
    // Give it time to block in recv.
    std::thread::sleep(Duration::from_millis(50));
    assert!(!thread_is_runnable(tid));
    stop.send(()).unwrap();
    sleeper.join().unwrap();
    assert!(!thread_is_runnable(-1));
}

#[test]
fn the_overrun_message_is_cut_at_its_buffer() {
    let mut message = SignalMessage::new();
    message.push(&[b'x'; 300]);
    assert_eq!(message.bytes().len(), 256);
}

#[test]
fn a_new_thread_is_not_settled() {
    let age = std::thread::spawn(|| thread_age(current_tid()))
        .join()
        .unwrap();
    assert!(age.is_some_and(|age| age < THREAD_SETTLE_AGE));
}

#[test]
fn ui_floor_follows_frames_with_a_hold() {
    let start = Instant::now();
    let mut floor = UiFloor::with_state(true, start);
    // Threads start raised; an idle compositor lowers them after the hold.
    assert_eq!(floor.transition(false, start), None);
    assert_eq!(
        floor.limit_dispatch_timeout(start, Duration::from_secs(1)),
        UI_FLOOR_HOLD
    );
    let expired = start + UI_FLOOR_HOLD;
    assert_eq!(floor.transition(false, expired), Some(false));
    assert_eq!(floor.transition(false, expired), None);
    // Lowered, the floor never shortens an idle sleep.
    let idle = Duration::from_secs(5);
    assert_eq!(floor.limit_dispatch_timeout(expired, idle), idle);

    let frame = expired + Duration::from_secs(1);
    assert_eq!(floor.transition(true, frame), Some(true));
    assert_eq!(floor.transition(true, frame), None);
    // A gap shorter than the hold between frames keeps it.
    let gap = frame + UI_FLOOR_HOLD / 2;
    assert_eq!(floor.transition(false, gap), None);
    assert_eq!(floor.transition(true, gap), None);
    assert_eq!(floor.transition(false, gap + UI_FLOOR_HOLD), Some(false));
}

#[test]
fn unconfigured_ui_floor_changes_nothing() {
    let start = Instant::now();
    let mut floor = UiFloor::with_state(false, start);
    assert_eq!(floor.transition(true, start), None);
    assert_eq!(floor.transition(false, start + UI_FLOOR_HOLD), None);
    let idle = Duration::from_secs(5);
    assert_eq!(floor.limit_dispatch_timeout(start, idle), idle);
}

#[test]
fn priority_guard_backoff_steps_up_and_resets_on_drift() {
    let mut backoff = PriorityGuardBackoff::new();
    assert_eq!(backoff.interval(), Duration::from_secs(2));
    backoff.record_scan(false);
    assert_eq!(backoff.interval(), Duration::from_secs(5));
    backoff.record_scan(false);
    assert_eq!(backoff.interval(), Duration::from_secs(15));
    backoff.record_scan(false);
    assert_eq!(backoff.interval(), Duration::from_secs(60));
    // Steady state remains capped at 60 s across subsequent clean scans.
    backoff.record_scan(false);
    assert_eq!(backoff.interval(), Duration::from_secs(60));
    // Correcting a drift immediately resets back to 2 s.
    backoff.record_scan(true);
    assert_eq!(backoff.interval(), Duration::from_secs(2));
    // Wake reset also returns to 2 s from any higher step.
    backoff.record_scan(false);
    backoff.record_scan(false);
    assert_eq!(backoff.interval(), Duration::from_secs(15));
    backoff.reset();
    assert_eq!(backoff.interval(), Duration::from_secs(2));
}

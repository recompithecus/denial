use std::time::{Duration, Instant};

use super::{
    HeapTrimPolicy, RuntimeState, STARTUP_HEAP_TRIM_DELAY, gamma_topology_changed,
    gamma_work_pending, output_control_publication_became_dirty,
    output_control_publication_deferred, output_transaction_waiting,
};

#[test]
fn gamma_gate_runs_at_initialization_and_only_for_new_work() {
    assert!(gamma_topology_changed::<u8>(None, [].into_iter()));
    assert!(!gamma_topology_changed(Some(&[1, 2]), [1, 2].into_iter()));
    assert!(gamma_topology_changed(Some(&[1, 2]), [2, 1].into_iter()));
    assert!(gamma_topology_changed(Some(&[1, 2]), [1, 3].into_iter()));
    assert!(!gamma_work_pending(false, false, false, false));
    assert!(gamma_work_pending(false, true, false, false));
    assert!(gamma_work_pending(false, false, true, false));
    assert!(gamma_work_pending(false, false, false, true));
    assert!(gamma_work_pending(true, false, false, false));
}

#[test]
fn resident_geometry_rollback_stops_frame_production_while_targets_drain() {
    assert!(output_transaction_waiting(false, false, true));
}

#[test]
fn idle_output_transaction_does_not_stop_frame_production() {
    assert!(!output_transaction_waiting(false, false, false));
}

#[test]
fn output_control_publication_waits_for_resident_geometry_reconfiguration() {
    let mut events = RuntimeState::default();
    assert!(!output_control_publication_deferred(&events));

    events.topology_dirty = true;
    assert!(!output_control_publication_deferred(&events));
    events.resident_geometry_reconfigure_requested = true;
    assert!(output_control_publication_deferred(&events));
}

#[test]
fn deferred_dirty_publication_does_not_starve_rollback_reconfiguration() {
    assert!(output_control_publication_became_dirty(false, true));
    assert!(!output_control_publication_became_dirty(true, true));
}

#[test]
fn heap_trim_runs_once_after_startup_quiescence_and_on_dpms_off() {
    let start = Instant::now();
    let mut policy = HeapTrimPolicy::new(start, true);

    // Before the startup delay, no trim fires and dispatch wakes at the deadline.
    let early = start + Duration::from_secs(2);
    assert!(!policy.should_trim(early, false, true));
    assert_eq!(
        policy.limit_dispatch_timeout(early, Duration::from_secs(30)),
        STARTUP_HEAP_TRIM_DELAY - Duration::from_secs(2)
    );

    // At the startup deadline during active frames, trim is deferred without
    // forcing a zero-timeout spin.
    let due = start + STARTUP_HEAP_TRIM_DELAY;
    assert!(!policy.should_trim(due, true, true));
    assert_eq!(
        policy.limit_dispatch_timeout(due, Duration::from_secs(30)),
        Duration::from_secs(30)
    );

    // On the first quiescent turn, the startup trim fires once and disarms.
    assert!(policy.should_trim(due, false, true));
    assert!(!policy.should_trim(due + Duration::from_secs(1), false, true));

    // Transitioning all outputs to DPMS-off trims once, not on every tick while off.
    assert!(policy.should_trim(due + Duration::from_secs(2), true, false));
    assert!(!policy.should_trim(due + Duration::from_secs(3), false, false));

    // Waking up does not trim; the next DPMS-off transition trims again.
    assert!(!policy.should_trim(due + Duration::from_secs(4), false, true));
    assert!(policy.should_trim(due + Duration::from_secs(5), false, false));
}

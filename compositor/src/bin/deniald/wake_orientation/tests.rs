use super::*;

const G: f64 = 9.8;

/// The vector of a device turned `degrees` clockwise from upright portrait,
/// tilted `tilt` degrees from flat.
fn held(degrees: f64, tilt: f64) -> [f64; 3] {
    let (sin, cos) = degrees.to_radians().sin_cos();
    let plane = G * tilt.to_radians().sin();
    [plane * sin, plane * cos, G * tilt.to_radians().cos()]
}

fn reading(degrees: f64) -> Gravity {
    Gravity(Some(held(degrees, 80.0)))
}

/// A session whose sensor read `orientation` while the panel was lit.
fn after_reading(orientation: Orientation) -> WakeOrientation {
    let mut wake = WakeOrientation::default();
    assert_eq!(wake.note_orientation(orientation), Some(orientation));
    wake
}

#[test]
fn edge_up_names_the_edge_pointing_up() {
    let none = Orientation::Undefined;
    assert_eq!(edge_up(held(0.0, 80.0), none), Some(Orientation::Normal));
    assert_eq!(edge_up(held(90.0, 80.0), none), Some(Orientation::RightUp));
    assert_eq!(
        edge_up(held(180.0, 80.0), none),
        Some(Orientation::BottomUp)
    );
    assert_eq!(edge_up(held(270.0, 80.0), none), Some(Orientation::LeftUp));
}

#[test]
fn edge_up_keeps_nothing_flat_or_falling() {
    assert_eq!(edge_up(held(90.0, 20.0), Orientation::Normal), None);
    assert_eq!(edge_up([0.0, 0.0, 0.0], Orientation::Normal), None);
}

#[test]
fn edge_up_keeps_the_current_edge_near_a_diagonal() {
    // 55 degrees: past the diagonal, within the hysteresis.
    assert_eq!(
        edge_up(held(55.0, 80.0), Orientation::Normal),
        Some(Orientation::Normal)
    );
    assert_eq!(
        edge_up(held(55.0, 80.0), Orientation::Undefined),
        Some(Orientation::RightUp)
    );
    assert_eq!(
        edge_up(held(65.0, 80.0), Orientation::Normal),
        Some(Orientation::RightUp)
    );
}

#[test]
fn a_session_without_a_reading_wakes_at_once() {
    let mut wake = WakeOrientation::default();
    assert!(!wake.hold(true, Instant::now()));
    assert!(!wake.wants_orientation());
    assert!(!wake.take_began());
}

#[test]
fn a_locked_rotation_wakes_at_once() {
    let mut wake = after_reading(Orientation::Normal);
    assert!(!wake.hold(false, Instant::now()));
    assert!(!wake.wants_orientation());
}

#[test]
fn a_wake_held_the_same_way_lights_after_the_first_vector() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::Normal);
    assert!(wake.hold(true, start));
    assert!(wake.take_began());
    assert!(wake.wants_orientation());
    assert!(wake.wants_gravity());
    // The claim repeats the last edge; the panel still waits.
    assert_eq!(
        wake.note_orientation(Orientation::Normal),
        Some(Orientation::Normal)
    );
    wake.note_settled(true);
    assert!(wake.hold(true, start + Duration::from_millis(10)));
    let at = start + Duration::from_millis(40);
    assert_eq!(wake.note_gravity(reading(10.0), at), None);
    assert!(!wake.wants_gravity());
    assert!(!wake.hold(true, at));
    assert!(!wake.wants_orientation());
    assert_eq!(wake.expire(at + CONFIRM_BOUND), None);
}

#[test]
fn a_device_turned_while_dark_lights_turned_and_steinerd_agrees() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::Normal);
    assert!(wake.hold(true, start));
    let at = start + Duration::from_millis(40);
    assert_eq!(
        wake.note_gravity(reading(270.0), at),
        Some(Orientation::LeftUp)
    );
    // Lit only once the panel takes the new rotation.
    wake.note_settled(false);
    assert!(wake.hold(true, at));
    wake.note_settled(true);
    assert!(!wake.hold(true, at));
    // The claim's own repeat of the old edge, arriving late, is not news.
    assert_eq!(wake.note_orientation(Orientation::Normal), None);
    // steinerd settles on the same edge.
    let confirmed = at + Duration::from_millis(330);
    assert_eq!(
        wake.note_orientation(Orientation::LeftUp),
        Some(Orientation::LeftUp)
    );
    assert_eq!(wake.expire(confirmed + CONFIRM_BOUND), None);
}

#[test]
fn steinerd_keeps_the_old_edge_and_the_panel_returns_to_it() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::Normal);
    assert!(wake.hold(true, start));
    let at = start + Duration::from_millis(40);
    assert_eq!(
        wake.note_gravity(reading(90.0), at),
        Some(Orientation::RightUp)
    );
    assert_eq!(wake.expire(at + CONFIRM_BOUND / 2), None);
    assert_eq!(wake.expire(at + CONFIRM_BOUND), Some(Orientation::Normal));
    assert_eq!(wake.expire(at + CONFIRM_BOUND * 2), None);
}

#[test]
fn a_sensor_that_does_not_answer_keeps_the_panel_dark_for_the_bound_only() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::RightUp);
    assert!(wake.hold(true, start));
    assert!(wake.hold(true, start + WAKE_BOUND / 2));
    assert_eq!(
        wake.limit_dispatch_timeout(start, Duration::from_secs(30)),
        WAKE_BOUND
    );
    assert!(!wake.hold(true, start + WAKE_BOUND));
    assert!(!wake.wants_gravity());
    assert!(!wake.wants_orientation());
    // A vector after the wake lit changes nothing.
    assert_eq!(wake.note_gravity(reading(0.0), start + WAKE_BOUND), None);
}

#[test]
fn a_service_without_the_vector_ends_the_wait() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::LeftUp);
    assert!(wake.hold(true, start));
    wake.note_settled(true);
    assert_eq!(wake.note_gravity(Gravity::NONE, start), None);
    assert!(!wake.hold(true, start));
}

#[test]
fn a_flat_device_keeps_the_reported_edge() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::LeftUp);
    assert!(wake.hold(true, start));
    wake.note_settled(true);
    assert_eq!(
        wake.note_gravity(Gravity(Some(held(0.0, 5.0))), start),
        None
    );
    assert!(!wake.hold(true, start));
}

#[test]
fn locking_during_the_hold_lights_at_once() {
    let start = Instant::now();
    let mut wake = after_reading(Orientation::Normal);
    assert!(wake.hold(true, start));
    assert!(!wake.hold(false, start));
    assert!(!wake.wants_gravity());
    // The next wake starts its own hold.
    assert!(wake.hold(true, start + Duration::from_secs(1)));
}

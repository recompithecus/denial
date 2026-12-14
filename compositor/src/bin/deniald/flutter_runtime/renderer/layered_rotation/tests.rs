use super::*;

fn close(actual: f64, expected: f64) {
    assert!(
        (actual - expected).abs() < 1e-3,
        "{actual} is not {expected}"
    );
}

#[test]
fn crossfade_follows_android_screen_rotation() {
    let rotation = LayeredRotation::new(RotationAnimation::Crossfade, -1).unwrap();
    assert_eq!(rotation.duration(), Duration::from_millis(283));
    let start = rotation.sample(Duration::ZERO);
    close(start.new.angle, FRAC_PI_2);
    close(start.old.angle, 0.0);
    close(start.old.opacity, 1.0);
    close(start.new.opacity, 0.0);
    // The snapshot is gone at 116 ms; the new layout starts at 83 ms.
    let at = |ms| rotation.sample(Duration::from_millis(ms));
    close(at(83).new.opacity, 0.0);
    assert!(at(100).new.opacity > 0.0);
    close(at(116).old.opacity, 0.0);
    // The layers stay a quarter turn apart while they turn.
    let middle = at(140);
    close(middle.new.angle - middle.old.angle, FRAC_PI_2);
    assert!(middle.new.angle > 0.0 && middle.new.angle < FRAC_PI_2);
    assert!(!middle.complete);
    let end = at(283);
    assert!(end.complete);
    close(end.new.angle, 0.0);
    close(end.new.opacity, 1.0);
    close(end.old.opacity, 0.0);
    assert_eq!(
        LayeredRotation::new(RotationAnimation::Crossfade, 2)
            .unwrap()
            .duration(),
        Duration::from_millis(383)
    );
}

#[test]
fn fade_goes_through_black_without_turning() {
    let rotation = LayeredRotation::new(RotationAnimation::Fade, 1).unwrap();
    assert_eq!(rotation.duration(), Duration::from_millis(320));
    let at = |ms| rotation.sample(Duration::from_millis(ms));
    for ms in [0, 60, 120, 200, 320] {
        close(at(ms).new.angle, 0.0);
        close(at(ms).old.angle, 0.0);
    }
    close(at(120).old.opacity, 0.0);
    close(at(120).new.opacity, 0.0);
    assert!(at(60).old.opacity > 0.0 && at(60).old.opacity < 1.0);
    close(at(320).new.opacity, 1.0);
    assert!(at(320).complete);
    assert!(LayeredRotation::new(RotationAnimation::Turn, 1).is_none());
}

#[test]
fn layers_turn_the_way_the_output_projection_does() {
    let (width, height) = (1216.0, 2688.0);
    let identity = super::super::RenderOutputTransform {
        scale_x: 1.0,
        skew_x: 0.0,
        translate_x: 0.0,
        skew_y: 0.0,
        scale_y: 1.0,
        translate_y: 0.0,
    };
    let angle = 0.7;
    let forward = super::super::output_projection::rotated_render_transform(
        identity, width, height, angle, 1.0, 1.0,
    );
    let inverse = panel_to_layer(angle, width, height);
    for (x, y) in [(0.0, 0.0), (100.0, 2000.0), (width, height)] {
        let panel_x = forward.scale_x * x + forward.skew_x * y + forward.translate_x;
        let panel_y = forward.skew_y * x + forward.scale_y * y + forward.translate_y;
        let u = f64::from(inverse[0]) * panel_x
            + f64::from(inverse[3]) * panel_y
            + f64::from(inverse[6]);
        let v = f64::from(inverse[1]) * panel_x
            + f64::from(inverse[4]) * panel_y
            + f64::from(inverse[7]);
        close(u, x / width);
        close(v, y / height);
    }
}

#[test]
fn the_snapshot_holds_until_windows_resize_or_the_timeout() {
    let now = Instant::now();
    let frame = Duration::from_millis(8);
    let mut run = LayeredRotationRun::new(now, Duration::from_millis(283));
    assert_eq!(run.step(now + frame, 1, false), LayeredRotationStep::Hold);
    assert_eq!(
        run.step(now + frame * 2, 2, true),
        LayeredRotationStep::Hold
    );
    let started = now + frame * 3;
    assert_eq!(run.step(started, 3, false), LayeredRotationStep::Start);
    assert_eq!(run.step(started + frame, 4, true), LayeredRotationStep::Run);
    assert_eq!(
        run.step(started + Duration::from_millis(283), 40, false),
        LayeredRotationStep::Complete
    );

    let mut stuck = LayeredRotationRun::new(now, Duration::from_millis(320));
    assert_eq!(
        stuck.step(now + LAYERED_ROTATION_HOLD_TIMEOUT, 0, true),
        LayeredRotationStep::Start
    );
}

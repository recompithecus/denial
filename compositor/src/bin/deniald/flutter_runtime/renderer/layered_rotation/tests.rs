use super::super::output_projection::{
    AnimatedOutputRotation, animated_rotation_transform, rotated_render_transform,
    shortest_rotation_delta,
};
use super::super::{OutputTransform, RenderOutputTransform};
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

const PANEL: (f64, f64) = (1216.0, 2688.0);

const IDENTITY: RenderOutputTransform = RenderOutputTransform {
    scale_x: 1.0,
    skew_x: 0.0,
    translate_x: 0.0,
    skew_y: 0.0,
    scale_y: 1.0,
    translate_y: 0.0,
};

/// Where the pass samples a layer for the panel pixel at `(x, y)` in
/// Flutter's target coordinates, the first row at the top. The GL target is
/// bottom-up, as the GL FBO the engine draws wraps: target row `y` is
/// `gl_FragCoord.y` `height - y`, and texture row `v` is the layer's
/// `1 - v`.
fn sampled_at(panel_to_layer: [f32; 9], (x, y): (f64, f64)) -> (f64, f64) {
    let matrix = panel_to_layer.map(f64::from);
    let fragment_y = PANEL.1 - y;
    let u = matrix[0] * x + matrix[3] * fragment_y + matrix[6];
    let v = matrix[1] * x + matrix[4] * fragment_y + matrix[7];
    (u, 1.0 - v)
}

/// The turn, clockwise on the panel, that the pass gives a layer: the
/// direction on the panel of the layer's own first row.
fn layer_turn(panel_to_layer: [f32; 9]) -> f64 {
    let center = (PANEL.0 * 0.5, PANEL.1 * 0.5);
    let (u, v) = sampled_at(panel_to_layer, center);
    let (u_x, v_x) = sampled_at(panel_to_layer, (center.0 + 1.0, center.1));
    let (u_y, v_y) = sampled_at(panel_to_layer, (center.0, center.1 + 1.0));
    // The panel to layer map in pixels, and the first column of its inverse.
    let (a, b) = ((u_x - u) * PANEL.0, (u_y - u) * PANEL.0);
    let (c, d) = ((v_x - v) * PANEL.1, (v_y - v) * PANEL.1);
    let determinant = a * d - b * c;
    (-c / determinant).atan2(d / determinant)
}

#[test]
fn layers_turn_the_way_the_output_projection_does() {
    let (width, height) = PANEL;
    let angle = 0.7;
    let forward = rotated_render_transform(IDENTITY, width, height, angle, 1.0, 1.0);
    let inverse = panel_to_layer(angle, width, height);
    for (x, y) in [(0.0, 0.0), (100.0, 2000.0), (width, height)] {
        let panel_x = forward.scale_x * x + forward.skew_x * y + forward.translate_x;
        let panel_y = forward.skew_y * x + forward.scale_y * y + forward.translate_y;
        let (u, v) = sampled_at(inverse, (panel_x, panel_y));
        close(u, x / width);
        close(v, y / height);
    }
    close(layer_turn(inverse), angle);
}

#[test]
fn crossfade_turns_left_up_counter_clockwise_as_the_turn_does() {
    let (width, height) = PANEL;
    let delta = shortest_rotation_delta(OutputTransform::Normal, OutputTransform::Rotate90);
    // Upstream's turn: the old layout, turned back by the initial angle, then
    // turned by the animation.
    let turn = AnimatedOutputRotation {
        frame_index: 0,
        initial_angle: -f64::from(delta) * FRAC_PI_2,
        initial_scale_x: width / height,
        initial_scale_y: height / width,
    };
    let before = rotated_render_transform(
        IDENTITY,
        width,
        height,
        -turn.initial_angle,
        turn.initial_scale_x,
        turn.initial_scale_y,
    );
    let rotation = LayeredRotation::new(RotationAnimation::Crossfade, delta).unwrap();
    let middle = rotation.duration() / 2;
    let progress = rotation.turn.unwrap().progress(middle);
    assert!(progress > 0.1 && progress < 0.9, "{progress}");
    let turned = animated_rotation_transform(before, width, height, turn, progress);
    // The old layout's first row on the panel, Y down: negative turns
    // counter-clockwise, as the device shows for left-up.
    let upstream = turned.skew_y.atan2(turned.scale_x);
    assert!(upstream < -0.1, "{upstream}");

    let sample = rotation.sample(middle);
    let snapshot = layer_turn(panel_to_layer(sample.old.angle, width, height));
    assert!(snapshot < -0.1, "{snapshot}");
    close(snapshot, sample.old.angle);
    // The new layout turns in from the old angle the same way.
    let new = layer_turn(panel_to_layer(sample.new.angle, width, height));
    close(new - snapshot, FRAC_PI_2);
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

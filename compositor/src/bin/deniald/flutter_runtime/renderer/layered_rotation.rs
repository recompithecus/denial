//! Layered output rotations: the frame shown before the rotation, kept as a
//! snapshot, drawn over the new layout after Flutter, each with its own turn
//! and opacity (`display.rotationAnimation`).
//!
//! `crossfade` is Android's screen rotation (`screen_rotate_*_{enter,exit}`,
//! the `config_screen_rotation_*` durations and WM Shell's
//! `ScreenRotationAnimation`): the snapshot turns out at its own size while it
//! fades, and the new layout, already at its final geometry, turns in from
//! the old angle and fades in over black. `fade` does not turn: the snapshot
//! fades out, then the new layout fades in.

use std::f64::consts::FRAC_PI_2;
use std::time::{Duration, Instant};

use super::RotationAnimation;

/// How long the snapshot waits for the windows on screen to commit buffers at
/// their new size before the animation runs anyway: Android's
/// `WINDOW_FREEZE_TIMEOUT_DURATION`.
const LAYERED_ROTATION_HOLD_TIMEOUT: Duration = Duration::from_millis(2000);

/// Frames presented under the held snapshot before the windows' configures
/// can be trusted: the first may still show the shell's old layout, and the
/// shell configures its windows while it builds the next.
const LAYERED_ROTATION_HOLD_FRAMES: u32 = 2;

/// A CSS `cubic-bezier(x1, y1, x2, y2)`, Android's `pathInterpolator`.
#[derive(Clone, Copy, Debug, PartialEq)]
struct CubicBezier(f64, f64, f64, f64);

impl CubicBezier {
    fn at(self, x: f64) -> f64 {
        let x = x.clamp(0.0, 1.0);
        let CubicBezier(x1, y1, x2, y2) = self;
        let curve = |a: f64, b: f64, t: f64| {
            let u = 1.0 - t;
            3.0 * u * u * t * a + 3.0 * u * t * t * b + t * t * t
        };
        // x(t) rises monotonically on [0, 1] for control x in [0, 1].
        let (mut low, mut high) = (0.0, 1.0);
        let mut t = x;
        for _ in 0..32 {
            let error = curve(x1, x2, t) - x;
            if error.abs() < 1e-7 {
                break;
            }
            if error > 0.0 {
                high = t;
            } else {
                low = t;
            }
            t = (low + high) * 0.5;
        }
        curve(y1, y2, t)
    }
}

/// `screen_rotation`: the turn of both layers.
const ROTATE: CubicBezier = CubicBezier(0.2, 0.0, 0.0, 1.0);
/// `screen_rotation_alpha_out`: the snapshot fading.
const CROSSFADE_OUT: CubicBezier = CubicBezier(0.57, 0.0, 0.71, 0.43);
/// `screen_rotation_alpha_in`: the new layout appearing.
const CROSSFADE_IN: CubicBezier = CubicBezier(0.15, 0.45, 0.33, 1.0);
/// Material's accelerate and decelerate curves for a fade-through.
const FADE_OUT: CubicBezier = CubicBezier(0.4, 0.0, 1.0, 1.0);
const FADE_IN: CubicBezier = CubicBezier(0.0, 0.0, 0.2, 1.0);

#[derive(Clone, Copy, Debug, PartialEq)]
struct Track {
    delay: Duration,
    duration: Duration,
    curve: CubicBezier,
}

impl Track {
    const fn new(delay_ms: u64, duration_ms: u64, curve: CubicBezier) -> Self {
        Self {
            delay: Duration::from_millis(delay_ms),
            duration: Duration::from_millis(duration_ms),
            curve,
        }
    }

    fn end(self) -> Duration {
        self.delay + self.duration
    }

    fn progress(self, elapsed: Duration) -> f64 {
        let linear = elapsed.saturating_sub(self.delay).as_secs_f64() / self.duration.as_secs_f64();
        self.curve.at(linear)
    }
}

/// One layer's place on the panel: its turn about the panel's centre in
/// Flutter's target coordinates (as `OutputRotationAnimation` turns), and
/// its opacity.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct RotationLayer {
    pub(crate) angle: f64,
    pub(crate) opacity: f64,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct LayeredRotationSample {
    /// The snapshot of the frame before the rotation, drawn on top.
    pub(crate) old: RotationLayer,
    /// The frame Flutter drew at the new geometry, drawn over black.
    pub(crate) new: RotationLayer,
    pub(crate) complete: bool,
}

/// The animation of one output whose transform changed.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct LayeredRotation {
    /// The new layout's angle when the animation starts; the old one's is 0.
    initial_angle: f64,
    turn: Option<Track>,
    fade_out: Track,
    fade_in: Track,
}

impl LayeredRotation {
    /// `delta` is the shortest turn between the transforms in quarter turns,
    /// as `shortest_rotation_delta` gives it. `Turn` is not layered.
    pub(crate) fn new(animation: RotationAnimation, delta: i8) -> Option<Self> {
        let initial_angle = -f64::from(delta) * FRAC_PI_2;
        match animation {
            RotationAnimation::Turn => None,
            // config_screen_rotation_total_90 and _180, fade_out, fade_in
            // and fade_in_delay.
            RotationAnimation::Crossfade => Some(Self {
                initial_angle,
                turn: Some(Track::new(
                    0,
                    if delta.abs() == 2 { 383 } else { 283 },
                    ROTATE,
                )),
                fade_out: Track::new(0, 116, CROSSFADE_OUT),
                fade_in: Track::new(83, 200, CROSSFADE_IN),
            }),
            RotationAnimation::Fade => Some(Self {
                initial_angle: 0.0,
                turn: None,
                fade_out: Track::new(0, 120, FADE_OUT),
                fade_in: Track::new(120, 200, FADE_IN),
            }),
        }
    }

    pub(crate) fn duration(&self) -> Duration {
        let turn = self.turn.map_or(Duration::ZERO, Track::end);
        turn.max(self.fade_out.end()).max(self.fade_in.end())
    }

    /// The snapshot alone, where the old frame was, while the windows resize.
    pub(crate) fn held(&self) -> LayeredRotationSample {
        LayeredRotationSample {
            old: RotationLayer {
                angle: 0.0,
                opacity: 1.0,
            },
            new: RotationLayer {
                angle: self.initial_angle,
                opacity: 0.0,
            },
            complete: false,
        }
    }

    pub(crate) fn sample(&self, elapsed: Duration) -> LayeredRotationSample {
        let turned = self.turn.map_or(1.0, |turn| turn.progress(elapsed));
        // Both layers turn together, a fixed quarter or half turn apart.
        let new_angle = self.initial_angle * (1.0 - turned);
        LayeredRotationSample {
            old: RotationLayer {
                angle: new_angle - self.initial_angle,
                opacity: 1.0 - self.fade_out.progress(elapsed),
            },
            new: RotationLayer {
                angle: new_angle,
                opacity: self.fade_in.progress(elapsed),
            },
            complete: elapsed >= self.duration(),
        }
    }
}

/// Maps a panel pixel (Flutter's target coordinates, the first row at the
/// top) to a coordinate in [0, 1] of a panel-sized layer turned by `angle`
/// about the panel's centre. Column-major, for a GLSL `mat3`.
pub(crate) fn panel_to_layer(angle: f64, width: f64, height: f64) -> [f32; 9] {
    // The inverse of the turn `rotated_render_transform` makes.
    let (sin, cos) = (-angle).sin_cos();
    let (center_x, center_y) = (width * 0.5, height * 0.5);
    let translate_x = center_x - cos * center_x + sin * center_y;
    let translate_y = center_y - sin * center_x - cos * center_y;
    [
        (cos / width) as f32,
        (sin / height) as f32,
        0.0,
        (-sin / width) as f32,
        (cos / height) as f32,
        0.0,
        (translate_x / width) as f32,
        (translate_y / height) as f32,
        1.0,
    ]
}

/// Whether the held snapshot may give way to the animation: the windows on
/// screen have committed their new size under enough presented frames, or
/// they took too long.
fn hold_over(held_for: Duration, presented: u32, windows_resizing: bool) -> bool {
    held_for >= LAYERED_ROTATION_HOLD_TIMEOUT
        || (presented >= LAYERED_ROTATION_HOLD_FRAMES && !windows_resizing)
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum LayeredRotationStep {
    /// The snapshot still covers the outputs.
    Hold,
    /// The animation starts now.
    Start,
    Run,
    /// The animation has drawn its last frame.
    Complete,
}

/// The platform thread's clock for the layered rotation of every output
/// that turned at once.
#[derive(Debug)]
pub(crate) struct LayeredRotationRun {
    held_since: Instant,
    started_at: Option<Instant>,
    duration: Duration,
}

impl LayeredRotationRun {
    pub(crate) fn new(now: Instant, duration: Duration) -> Self {
        Self {
            held_since: now,
            started_at: None,
            duration,
        }
    }

    /// `presented` counts the frames every output presented under the
    /// snapshot.
    pub(crate) fn step(
        &mut self,
        now: Instant,
        presented: u32,
        windows_resizing: bool,
    ) -> LayeredRotationStep {
        match self.started_at {
            Some(started_at) if now.saturating_duration_since(started_at) >= self.duration => {
                LayeredRotationStep::Complete
            }
            Some(_) => LayeredRotationStep::Run,
            None if hold_over(
                now.saturating_duration_since(self.held_since),
                presented,
                windows_resizing,
            ) =>
            {
                self.started_at = Some(now);
                LayeredRotationStep::Start
            }
            None => LayeredRotationStep::Hold,
        }
    }
}

#[cfg(test)]
mod tests {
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
}

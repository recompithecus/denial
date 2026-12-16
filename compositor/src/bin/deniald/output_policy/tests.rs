use std::sync::LazyLock;
use std::time::{Duration, Instant};

use super::*;

/// The monitors in these tests have shown a frame unless a test says not.
static SHOWN: LazyLock<MonitorChecks> = LazyLock::new(|| shown(&["DP-1", "HDMI-A-1"]));

/// When the flips in these tests complete.
static START: LazyLock<Instant> = LazyLock::new(Instant::now);

fn shown(names: &[&str]) -> MonitorChecks {
    let mut checks = MonitorChecks::default();
    for name in names {
        checks.record(name, MonitorFlip::Timed, *START);
    }
    checks
}

fn cover(lid_closed: bool, phone_screen_with_monitor: bool) -> PanelCover<'static> {
    PanelCover {
        lid_closed,
        phone_screen_with_monitor,
        monitors: &SHOWN,
    }
}

fn lid_open() -> PanelCover<'static> {
    cover(false, true)
}

fn lid_closed() -> PanelCover<'static> {
    cover(true, true)
}

fn monitor_only() -> PanelCover<'static> {
    cover(false, false)
}

fn monitor_only_lid_closed() -> PanelCover<'static> {
    cover(true, false)
}

fn names(names: &[&str]) -> BTreeSet<String> {
    names.iter().map(|name| (*name).to_owned()).collect()
}

#[test]
fn unplugging_the_preferred_display_lights_the_disabled_panel() {
    let selection = select_outputs(["DSI-1"], &names(&["DSI-1"]), lid_open());
    assert_eq!(selection.lit, names(&["DSI-1"]));
    assert_eq!(
        selection.policy,
        OutputPolicy::Fallback {
            output: "DSI-1".to_owned()
        }
    );
}

#[test]
fn a_connected_preferred_display_leaves_disabled_outputs_off() {
    let selection = select_outputs(["DP-1", "DSI-1"], &names(&["DSI-1"]), lid_open());
    assert_eq!(selection.lit, names(&["DP-1"]));
    assert_eq!(selection.unlit, ["DSI-1"]);
    assert_eq!(selection.policy, OutputPolicy::Preferred);
}

#[test]
fn fallback_prefers_a_visible_panel_over_an_external_display() {
    let selection = select_outputs(
        ["HDMI-A-1", "eDP-1"],
        &names(&["HDMI-A-1", "eDP-1"]),
        lid_open(),
    );
    assert_eq!(selection.lit, names(&["eDP-1"]));
}

#[test]
fn fallback_uses_an_external_display_when_the_lid_covers_the_panel() {
    let selection = select_outputs(
        ["HDMI-A-1", "eDP-1"],
        &names(&["HDMI-A-1", "eDP-1"]),
        lid_closed(),
    );
    assert_eq!(selection.lit, names(&["HDMI-A-1"]));
}

#[test]
fn a_covered_panel_is_never_lit_as_a_fallback() {
    let selection = select_outputs(["eDP-1"], &names(&["eDP-1"]), lid_closed());
    assert!(selection.lit.is_empty());
    assert_eq!(selection.policy, OutputPolicy::Covered);
}

#[test]
fn no_connected_output_is_not_a_policy_override() {
    let selection = select_outputs(std::iter::empty(), &names(&["DSI-1"]), lid_open());
    assert!(selection.lit.is_empty());
    assert_eq!(selection.policy, OutputPolicy::Preferred);
}

#[test]
fn closing_the_lid_turns_off_the_panel_only_while_another_display_stays_on() {
    let docked = select_outputs(["DP-1", "eDP-1"], &names(&[]), lid_closed());
    assert_eq!(docked.lit, names(&["DP-1"]));
    assert_eq!(
        docked.policy,
        OutputPolicy::Clamshell {
            covered: vec!["eDP-1".to_owned()],
            reason: CoverReason::Lid,
        }
    );

    let undocked = select_outputs(["eDP-1"], &names(&[]), lid_closed());
    assert_eq!(undocked.lit, names(&["eDP-1"]));
    assert_eq!(undocked.policy, OutputPolicy::Preferred);

    let external_disabled = select_outputs(["DP-1", "eDP-1"], &names(&["DP-1"]), lid_closed());
    assert_eq!(external_disabled.lit, names(&["eDP-1"]));
}

#[test]
fn only_the_fallback_and_covered_panels_are_decided_by_policy() {
    let docked = select_outputs(["DP-1", "eDP-1"], &names(&[]), lid_closed());
    assert!(docked.policy.overrides("eDP-1"));
    assert!(!docked.policy.overrides("DP-1"));

    let fallback = select_outputs(["DSI-1"], &names(&["DSI-1"]), lid_open());
    assert!(fallback.policy.overrides("DSI-1"));

    let preferred = select_outputs(["DP-1", "DSI-1"], &names(&["DSI-1"]), lid_open());
    assert!(!preferred.policy.overrides("DSI-1"));
}

#[test]
fn settings_changes_during_a_fallback_keep_the_saved_preference() {
    let saved = names(&["DSI-1"]);
    let reconciled = reconcile_disabled_outputs(&["DSI-1"], &saved, lid_open(), |_| true);
    assert_eq!(reconciled, saved);
}

#[test]
fn settings_changes_in_clamshell_mode_keep_the_panel_enabled() {
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "eDP-1"], &names(&[]), lid_closed(), |name| {
            name == "DP-1"
        });
    assert!(reconciled.is_empty());
}

#[test]
fn enabling_another_display_during_a_fallback_keeps_the_fallback_lit() {
    let reconciled = reconcile_disabled_outputs(
        &["DSI-1", "HDMI-A-1"],
        &names(&["DSI-1", "HDMI-A-1"]),
        lid_open(),
        |_| true,
    );
    assert!(reconciled.is_empty());
}

#[test]
fn explicit_toggles_become_saved_preferences() {
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &names(&[]), lid_open(), |name| {
            name == "DP-1"
        });
    assert_eq!(reconciled, names(&["DSI-1"]));

    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &names(&["DSI-1"]), lid_open(), |_| true);
    assert!(reconciled.is_empty());
}

#[test]
fn with_the_phone_screen_kept_on_a_monitor_never_covers_the_panel() {
    let docked = select_outputs(["DP-1", "DSI-1"], &names(&[]), lid_open());
    assert_eq!(docked.lit, names(&["DP-1", "DSI-1"]));
    assert_eq!(docked.policy, OutputPolicy::Preferred);
}

#[test]
fn a_connected_monitor_covers_the_panel_when_the_phone_screen_stays_off() {
    let docked = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only());
    assert_eq!(docked.lit, names(&["DP-1"]));
    assert_eq!(docked.unlit, ["DSI-1"]);
    assert_eq!(
        docked.policy,
        OutputPolicy::Clamshell {
            covered: vec!["DSI-1".to_owned()],
            reason: CoverReason::Monitor,
        }
    );

    // Without a monitor the panel is the phone again.
    let undocked = select_outputs(["DSI-1"], &names(&[]), monitor_only());
    assert_eq!(undocked.lit, names(&["DSI-1"]));
    assert_eq!(undocked.policy, OutputPolicy::Preferred);
}

#[test]
fn the_closed_lid_is_the_reason_whatever_the_phone_screen_setting() {
    let docked = select_outputs(["DP-1", "eDP-1"], &names(&[]), monitor_only_lid_closed());
    assert_eq!(docked.lit, names(&["DP-1"]));
    assert_eq!(
        docked.policy,
        OutputPolicy::Clamshell {
            covered: vec!["eDP-1".to_owned()],
            reason: CoverReason::Lid,
        }
    );

    let undocked = select_outputs(["eDP-1"], &names(&[]), monitor_only_lid_closed());
    assert_eq!(undocked.lit, names(&["eDP-1"]));
    assert_eq!(undocked.policy, OutputPolicy::Preferred);
}

#[test]
fn a_monitor_the_preferences_turn_off_leaves_the_panel_lit() {
    for cover in [monitor_only(), lid_open()] {
        let selection = select_outputs(["DP-1", "DSI-1"], &names(&["DP-1"]), cover);
        assert_eq!(selection.lit, names(&["DSI-1"]));
        assert_eq!(selection.unlit, ["DP-1"]);
        assert_eq!(selection.policy, OutputPolicy::Preferred);
    }
}

#[test]
fn a_monitor_covers_the_panel_beside_another_monitor_the_preferences_turn_off() {
    let selection = select_outputs(
        ["DP-1", "DSI-1", "HDMI-A-1"],
        &names(&["HDMI-A-1"]),
        monitor_only(),
    );
    assert_eq!(selection.lit, names(&["DP-1"]));
    assert_eq!(selection.unlit, ["DSI-1", "HDMI-A-1"]);
}

#[test]
fn the_saved_panel_preference_still_applies_beside_a_monitor() {
    for cover in [monitor_only(), lid_open()] {
        let selection = select_outputs(["DP-1", "DSI-1"], &names(&["DSI-1"]), cover);
        assert_eq!(selection.lit, names(&["DP-1"]));
        assert_eq!(selection.policy, OutputPolicy::Preferred);
    }
}

#[test]
fn fallback_lights_the_monitor_rather_than_a_panel_it_covers() {
    let both = names(&["DP-1", "DSI-1"]);
    let selection = select_outputs(["DP-1", "DSI-1"], &both, monitor_only());
    assert_eq!(selection.lit, names(&["DP-1"]));
    assert_eq!(
        selection.policy,
        OutputPolicy::Fallback {
            output: "DP-1".to_owned()
        }
    );

    // The panel is the fallback once the monitor leaves, and beside a
    // monitor while the phone screen stays on.
    let undocked = select_outputs(["DSI-1"], &names(&["DSI-1"]), monitor_only());
    assert_eq!(undocked.lit, names(&["DSI-1"]));
    let kept_on = select_outputs(["DP-1", "DSI-1"], &both, lid_open());
    assert_eq!(kept_on.lit, names(&["DSI-1"]));
}

#[test]
fn a_panel_alone_is_never_covered_by_the_phone_screen_setting() {
    let selection = select_outputs(["DSI-1", "eDP-1"], &names(&[]), monitor_only());
    assert_eq!(selection.lit, names(&["DSI-1", "eDP-1"]));
    assert_eq!(selection.policy, OutputPolicy::Preferred);
}

#[test]
fn panels_a_monitor_covers_are_decided_by_policy() {
    let docked = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only());
    assert!(docked.policy.overrides("DSI-1"));
    assert!(!docked.policy.overrides("DP-1"));
}

#[test]
fn settings_changes_while_a_monitor_covers_the_panel_keep_the_panel_enabled() {
    // Settings shows the covered panel as off; saving that must not
    // become `disabled=DSI-1`.
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &names(&[]), monitor_only(), |name| {
            name == "DP-1"
        });
    assert!(reconciled.is_empty());

    // Turning the monitor off in Settings is saved, and lights the panel.
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &names(&[]), monitor_only(), |name| {
            name == "DSI-1"
        });
    assert_eq!(reconciled, names(&["DP-1"]));
}

#[test]
fn a_saved_disabled_panel_survives_settings_changes_while_a_monitor_covers_it() {
    let saved = names(&["DSI-1"]);
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &saved, monitor_only(), |name| {
            name == "DP-1"
        });
    assert_eq!(reconciled, saved);
}

#[test]
fn every_connector_but_a_built_in_panel_covers_the_panels() {
    for name in ["DP-1", "HDMI-A-1", "DVI-D-1", "VGA-1", "USB-1"] {
        assert!(covers_internal_panels(name), "{name}");
    }
    for name in ["DSI-1", "eDP-1", "LVDS-1"] {
        assert!(!covers_internal_panels(name), "{name}");
    }
}

#[test]
fn only_a_dark_panel_beside_a_monitor_waits_for_the_monitor_to_leave() {
    assert!(panel_waits_for_monitor_removal("DSI-1", false, false));
    assert!(!panel_waits_for_monitor_removal("DSI-1", false, true));
    assert!(!panel_waits_for_monitor_removal("DSI-1", true, false));
    assert!(!panel_waits_for_monitor_removal("DP-1", false, false));
}

fn monitor_only_with(monitors: &MonitorChecks) -> PanelCover<'_> {
    PanelCover {
        lid_closed: false,
        phone_screen_with_monitor: false,
        monitors,
    }
}

fn record_untimed(checks: &mut MonitorChecks, name: &str, flips: u32) -> Vec<MonitorChange> {
    (0..flips)
        .filter_map(|_| checks.record(name, MonitorFlip::Untimed, *START))
        .collect()
}

#[test]
fn a_monitor_covers_the_panel_only_after_it_has_shown_a_frame() {
    let mut checks = MonitorChecks::default();
    let docked = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(docked.lit, names(&["DP-1", "DSI-1"]));
    assert_eq!(docked.policy, OutputPolicy::Preferred);

    assert_eq!(
        checks.record("DP-1", MonitorFlip::Timed, *START),
        Some(MonitorChange::Shown)
    );
    assert_eq!(checks.record("DP-1", MonitorFlip::Timed, *START), None);
    let shown = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(shown.lit, names(&["DP-1"]));
    assert_eq!(
        shown.policy,
        OutputPolicy::Clamshell {
            covered: vec!["DSI-1".to_owned()],
            reason: CoverReason::Monitor,
        }
    );
}

/// Records the flips after which a monitor that shows nothing fails.
fn fail(checks: &mut MonitorChecks, name: &str) -> Vec<MonitorChange> {
    record_untimed(checks, name, UNTIMED_FLIPS_BEFORE_FAILURE)
}

#[test]
fn a_monitor_that_shows_no_frame_is_turned_off_and_tried_again() {
    // A link that does not train completes its flips without a scanout time.
    let mut checks = MonitorChecks::default();
    assert!(record_untimed(&mut checks, "DP-1", UNTIMED_FLIPS_BEFORE_FAILURE - 1).is_empty());
    assert_eq!(
        record_untimed(&mut checks, "DP-1", 1),
        [MonitorChange::Resting]
    );

    // Off, with the panel lit, until the pause ends.
    let resting = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(resting.lit, names(&["DSI-1"]));
    assert_eq!(resting.unlit, ["DP-1"]);
    assert_eq!(resting.policy, OutputPolicy::Preferred);
    // Flips still in flight when it was turned off change nothing.
    assert_eq!(checks.record("DP-1", MonitorFlip::Untimed, *START), None);
    assert!(checks.dark("DP-1"));

    // The event loop wakes when the pause ends, and not before it lights
    // the monitor again.
    let long = Duration::from_secs(60);
    assert_eq!(
        checks.limit_dispatch_timeout(*START, long),
        MONITOR_RETRY_DELAY
    );
    let almost = *START + MONITOR_RETRY_DELAY - Duration::from_millis(1);
    assert!(checks.retry_due(almost).is_empty());
    assert_eq!(checks.retry_due(*START + MONITOR_RETRY_DELAY), ["DP-1"]);
    let retried = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(retried.lit, names(&["DP-1", "DSI-1"]));

    // The link trained on the retry: the monitor covers the panel.
    assert_eq!(
        checks.record("DP-1", MonitorFlip::Timed, *START),
        Some(MonitorChange::Shown)
    );
    let shown = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(shown.lit, names(&["DP-1"]));
}

#[test]
fn a_monitor_that_shows_nothing_after_its_retries_stays_off_until_it_reconnects() {
    let mut checks = MonitorChecks::default();
    for _ in 0..MONITOR_RETRIES {
        assert_eq!(fail(&mut checks, "DP-1"), [MonitorChange::Resting]);
        assert_eq!(checks.retry_due(*START + MONITOR_RETRY_DELAY), ["DP-1"]);
    }
    assert_eq!(fail(&mut checks, "DP-1"), [MonitorChange::Failed]);

    // No pause ends and no later flip lights it again.
    let later = *START + MONITOR_RETRY_DELAY * 100;
    assert!(checks.retry_due(later).is_empty());
    assert_eq!(checks.record("DP-1", MonitorFlip::Timed, later), None);
    assert_eq!(
        checks.limit_dispatch_timeout(*START, Duration::from_secs(60)),
        Duration::from_secs(60)
    );
    let selection = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(selection.lit, names(&["DSI-1"]));
    assert_eq!(selection.unlit, ["DP-1"]);

    // Unplugged and connected again, it gets a new chance.
    checks.retain_connected(|name| name == "DSI-1");
    assert_eq!(
        checks.record("DP-1", MonitorFlip::Timed, later),
        Some(MonitorChange::Shown)
    );
    let reconnected = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(reconnected.lit, names(&["DP-1"]));
}

#[test]
fn a_monitor_whose_frames_stop_showing_lights_the_panel_again() {
    let mut checks = shown(&["DP-1"]);
    assert!(record_untimed(&mut checks, "DP-1", UNTIMED_FLIPS_BEFORE_FAILURE - 1).is_empty());
    let still_covered = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(still_covered.lit, names(&["DP-1"]));

    assert_eq!(
        record_untimed(&mut checks, "DP-1", 1),
        [MonitorChange::Resting]
    );
    let uncovered = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
    assert_eq!(uncovered.lit, names(&["DSI-1"]));
    assert_eq!(uncovered.policy, OutputPolicy::Preferred);
}

#[test]
fn a_monitor_that_showed_frames_gets_its_retries_again() {
    let mut checks = MonitorChecks::default();
    for _ in 0..MONITOR_RETRIES {
        fail(&mut checks, "DP-1");
        checks.retry_due(*START + MONITOR_RETRY_DELAY);
    }
    checks.record("DP-1", MonitorFlip::Timed, *START);
    assert_eq!(fail(&mut checks, "DP-1"), [MonitorChange::Resting]);
}

#[test]
fn a_stalled_monitor_is_turned_off_and_lights_the_panel_at_once() {
    for mut checks in [MonitorChecks::default(), shown(&["DP-1"])] {
        assert_eq!(
            checks.record("DP-1", MonitorFlip::Stalled, *START),
            Some(MonitorChange::Resting)
        );
        assert_eq!(checks.record("DP-1", MonitorFlip::Stalled, *START), None);
        let selection = select_outputs(["DP-1", "DSI-1"], &names(&[]), monitor_only_with(&checks));
        assert_eq!(selection.lit, names(&["DSI-1"]));
    }
}

#[test]
fn a_monitor_left_off_is_never_the_fallback() {
    // The preferences turn the panel off; the lid is open.
    let mut checks = MonitorChecks::default();
    fail(&mut checks, "DP-1");
    let selection = select_outputs(
        ["DP-1", "DSI-1"],
        &names(&["DSI-1"]),
        monitor_only_with(&checks),
    );
    assert_eq!(selection.lit, names(&["DSI-1"]));
    assert_eq!(
        selection.policy,
        OutputPolicy::Fallback {
            output: "DSI-1".to_owned()
        }
    );
}

#[test]
fn a_shown_frame_ends_a_run_of_flips_without_a_scanout_time() {
    // A wake or a new mode can leave a flip or two without one.
    let mut checks = shown(&["DP-1"]);
    for _ in 0..3 {
        assert!(record_untimed(&mut checks, "DP-1", UNTIMED_FLIPS_BEFORE_FAILURE - 1).is_empty());
        assert_eq!(checks.record("DP-1", MonitorFlip::Timed, *START), None);
    }
    assert!(checks.shown("DP-1"));
}

#[test]
fn only_a_lit_monitor_that_has_shown_a_frame_covers_the_panel() {
    // DP-1 showed a frame, but the preferences turn it off; HDMI-A-1 has
    // shown nothing yet.
    let checks = shown(&["DP-1"]);
    let selection = select_outputs(
        ["DP-1", "DSI-1", "HDMI-A-1"],
        &names(&["DP-1"]),
        monitor_only_with(&checks),
    );
    assert_eq!(selection.lit, names(&["DSI-1", "HDMI-A-1"]));
    assert_eq!(selection.policy, OutputPolicy::Preferred);
}

#[test]
fn fallback_lights_the_panel_beside_a_monitor_that_has_shown_nothing() {
    let checks = MonitorChecks::default();
    let both = names(&["DP-1", "DSI-1"]);
    let selection = select_outputs(["DP-1", "DSI-1"], &both, monitor_only_with(&checks));
    assert_eq!(selection.lit, names(&["DSI-1"]));
}

#[test]
fn the_lid_covers_the_panel_whatever_the_monitor_shows() {
    let checks = MonitorChecks::default();
    let cover = PanelCover {
        lid_closed: true,
        phone_screen_with_monitor: false,
        monitors: &checks,
    };
    let selection = select_outputs(["DP-1", "eDP-1"], &names(&[]), cover);
    assert_eq!(selection.lit, names(&["DP-1"]));
}

#[test]
fn built_in_panels_are_never_checked() {
    let mut checks = MonitorChecks::default();
    assert_eq!(checks.record("DSI-1", MonitorFlip::Timed, *START), None);
    assert_eq!(checks.record("eDP-1", MonitorFlip::Stalled, *START), None);
    assert!(!checks.shown("DSI-1"));
}

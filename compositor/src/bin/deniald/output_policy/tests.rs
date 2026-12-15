use super::*;

fn names(names: &[&str]) -> BTreeSet<String> {
    names.iter().map(|name| (*name).to_owned()).collect()
}

#[test]
fn unplugging_the_preferred_display_lights_the_disabled_panel() {
    let selection = select_outputs(["DSI-1"], &names(&["DSI-1"]), false);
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
    let selection = select_outputs(["DP-1", "DSI-1"], &names(&["DSI-1"]), false);
    assert_eq!(selection.lit, names(&["DP-1"]));
    assert_eq!(selection.unlit, ["DSI-1"]);
    assert_eq!(selection.policy, OutputPolicy::Preferred);
}

#[test]
fn fallback_prefers_a_visible_panel_over_an_external_display() {
    let selection =
        select_outputs(["HDMI-A-1", "eDP-1"], &names(&["HDMI-A-1", "eDP-1"]), false);
    assert_eq!(selection.lit, names(&["eDP-1"]));
}

#[test]
fn fallback_uses_an_external_display_when_the_lid_covers_the_panel() {
    let selection = select_outputs(["HDMI-A-1", "eDP-1"], &names(&["HDMI-A-1", "eDP-1"]), true);
    assert_eq!(selection.lit, names(&["HDMI-A-1"]));
}

#[test]
fn a_covered_panel_is_never_lit_as_a_fallback() {
    let selection = select_outputs(["eDP-1"], &names(&["eDP-1"]), true);
    assert!(selection.lit.is_empty());
    assert_eq!(selection.policy, OutputPolicy::Covered);
}

#[test]
fn no_connected_output_is_not_a_policy_override() {
    let selection = select_outputs(std::iter::empty(), &names(&["DSI-1"]), false);
    assert!(selection.lit.is_empty());
    assert_eq!(selection.policy, OutputPolicy::Preferred);
}

#[test]
fn closing_the_lid_turns_off_the_panel_only_while_another_display_stays_on() {
    let docked = select_outputs(["DP-1", "eDP-1"], &names(&[]), true);
    assert_eq!(docked.lit, names(&["DP-1"]));
    assert_eq!(
        docked.policy,
        OutputPolicy::Clamshell {
            covered: vec!["eDP-1".to_owned()]
        }
    );

    let undocked = select_outputs(["eDP-1"], &names(&[]), true);
    assert_eq!(undocked.lit, names(&["eDP-1"]));
    assert_eq!(undocked.policy, OutputPolicy::Preferred);

    let external_disabled = select_outputs(["DP-1", "eDP-1"], &names(&["DP-1"]), true);
    assert_eq!(external_disabled.lit, names(&["eDP-1"]));
}

#[test]
fn only_the_fallback_and_covered_panels_are_decided_by_policy() {
    let docked = select_outputs(["DP-1", "eDP-1"], &names(&[]), true);
    assert!(docked.policy.overrides("eDP-1"));
    assert!(!docked.policy.overrides("DP-1"));

    let fallback = select_outputs(["DSI-1"], &names(&["DSI-1"]), false);
    assert!(fallback.policy.overrides("DSI-1"));

    let preferred = select_outputs(["DP-1", "DSI-1"], &names(&["DSI-1"]), false);
    assert!(!preferred.policy.overrides("DSI-1"));
}

#[test]
fn settings_changes_during_a_fallback_keep_the_saved_preference() {
    let saved = names(&["DSI-1"]);
    let reconciled = reconcile_disabled_outputs(&["DSI-1"], &saved, false, |_| true);
    assert_eq!(reconciled, saved);
}

#[test]
fn settings_changes_in_clamshell_mode_keep_the_panel_enabled() {
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "eDP-1"], &names(&[]), true, |name| {
            name == "DP-1"
        });
    assert!(reconciled.is_empty());
}

#[test]
fn enabling_another_display_during_a_fallback_keeps_the_fallback_lit() {
    let reconciled = reconcile_disabled_outputs(
        &["DSI-1", "HDMI-A-1"],
        &names(&["DSI-1", "HDMI-A-1"]),
        false,
        |_| true,
    );
    assert!(reconciled.is_empty());
}

#[test]
fn explicit_toggles_become_saved_preferences() {
    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &names(&[]), false, |name| {
            name == "DP-1"
        });
    assert_eq!(reconciled, names(&["DSI-1"]));

    let reconciled =
        reconcile_disabled_outputs(&["DP-1", "DSI-1"], &names(&["DSI-1"]), false, |_| true);
    assert!(reconciled.is_empty());
}

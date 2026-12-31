use super::*;

fn test_baseline(
    texture_id: i64,
    merged_texture_id: Option<i64>,
) -> flutter_runtime::DirectBypassBaseline {
    flutter_runtime::DirectBypassBaseline::for_test(texture_id, merged_texture_id)
}

#[test]
fn tracker_allows_only_clean_shell_with_matching_direct_texture_and_resumes_cleanly() {
    let output = OutputId(1);
    let baseline = test_baseline(101, None);
    let mut tracker = DirectBypassTracker::default();

    // Untracked / initial output cannot bypass before a normal Flutter render completes.
    tracker.record_texture_updates(output, [101]);
    assert!(!tracker.can_bypass(output, &baseline));

    // First normal Flutter render completes -> shell is now clean.
    tracker.note_flutter_dispatched(output, 1);
    tracker.complete_flutter_render(output, 1, false, Some(5));

    // No dirty texture yet -> nothing to bypass.
    assert!(!tracker.can_bypass(output, &baseline));

    // Direct client commits a fresh frame -> eligible for bypass!
    tracker.record_texture_updates(output, [101]);
    assert!(tracker.can_bypass(output, &baseline));

    // Bypass completes and records texture 101 for future Flutter resume.
    tracker.complete_bypass(output, &baseline, false);
    assert!(!tracker.can_bypass(output, &baseline));

    // Another client texture dirty alongside direct texture -> fallback.
    tracker.record_texture_updates(output, [101, 202]);
    assert!(!tracker.can_bypass(output, &baseline));

    // Shell becomes dirty (e.g. Dart frame / OSD) -> fallback, and resume
    // hands bypassed texture 101 back to Flutter so damage catches up.
    tracker.mark_all_shell_dirty();
    assert!(!tracker.can_bypass(output, &baseline));
    let mut resume = Vec::new();
    tracker.take_bypassed_textures_for_resume(output, &mut resume);
    assert_eq!(resume, vec![101]);
    // Second take is empty.
    resume.clear();
    tracker.take_bypassed_textures_for_resume(output, &mut resume);
    assert!(resume.is_empty());

    // Normal Flutter render dispatches; while it is in-flight, direct client
    // commits another buffer. Completing the older Flutter render must clear
    // shell_dirty while keeping texture 101 pending for immediate bypass.
    tracker.note_flutter_dispatched(output, 2);
    tracker.record_texture_updates(output, [101]);
    tracker.complete_flutter_render(output, 2, true, Some(5));
    assert!(tracker.can_bypass(output, &baseline));
}

#[test]
fn tracker_supports_merged_native_window_dependent_texture_and_blocks_on_shell_dirty() {
    let output = OutputId(2);
    let merged = (1_i64 << 62) | 9;
    let baseline = test_baseline(55, Some(merged));
    let mut tracker = DirectBypassTracker::default();

    tracker.note_flutter_dispatched(output, 1);
    tracker.complete_flutter_render(output, 1, false, Some(5));

    // Both surface texture 55 and its dependent merged texture are allowed.
    tracker.record_texture_updates(output, [55, merged]);
    assert!(tracker.can_bypass(output, &baseline));
    tracker.complete_bypass(output, &baseline, false);

    // Only the merged texture without the surface texture is not enough.
    tracker.record_texture_updates(output, [merged]);
    assert!(!tracker.can_bypass(output, &baseline));

    // Per-output shell dirty (e.g. refresh switch) blocks bypass until next
    // Flutter render completes, and reset clears all state.
    tracker.record_texture_updates(output, [55, merged]);
    tracker.mark_shell_dirty(output);
    assert!(!tracker.can_bypass(output, &baseline));
    tracker.reset();
    tracker.record_texture_updates(output, [55, merged]);
    assert!(!tracker.can_bypass(output, &baseline));
}

#[test]
fn tracker_gates_retained_replay_on_clean_shell_and_metadata_revision_and_resumes() {
    let output = OutputId(3);
    let mut tracker = DirectBypassTracker::default();

    // Dirty textures before first Flutter render cannot replay.
    tracker.record_texture_updates(output, [201, 202]);
    assert!(tracker.retained_dirty_textures(output, 10).is_none());

    // Complete a normal Flutter render at metadata revision 10.
    tracker.note_flutter_dispatched(output, 1);
    tracker.complete_flutter_render(output, 1, false, Some(10));
    assert!(tracker.retained_dirty_textures(output, 10).is_none());

    // Multiple client windows update while shell is clean -> retained replay
    // receives all dirty textures when metadata revision matches.
    tracker.record_texture_updates(output, [201, 202]);
    assert_eq!(
        tracker.retained_dirty_textures(output, 10),
        Some(vec![201, 202])
    );
    // Metadata revision bump immediately blocks retained replay.
    assert!(tracker.retained_dirty_textures(output, 11).is_none());

    // Completing retained replay clears dirty_textures and queues them for
    // resume when Flutter later wakes up.
    tracker.complete_retained_replay(output, &[201, 202], false);
    assert!(tracker.retained_dirty_textures(output, 10).is_none());

    // Shell becomes dirty -> blocks replay, and resume hands back replayed textures.
    tracker.record_texture_updates(output, [201]);
    tracker.mark_shell_dirty(output);
    assert!(tracker.retained_dirty_textures(output, 10).is_none());
    let mut resume = Vec::new();
    tracker.take_bypassed_textures_for_resume(output, &mut resume);
    assert_eq!(resume, vec![201, 202]);
}

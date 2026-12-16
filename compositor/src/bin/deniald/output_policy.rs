//! Runtime display policy layered over the saved output preferences.
//!
//! `outputs.conf` records which outputs the user wants lit. This policy
//! decides which connected outputs are lit right now. A closed lid covers the
//! built-in panels, and so does a connected monitor that has shown a frame
//! when the user keeps the phone's screen off beside a monitor. Unplugging
//! every preferred output must not leave the desktop dark while another
//! connected output could show it. These decisions are never saved: once a
//! preferred output returns, the lid opens or the monitor leaves, the saved
//! preferences apply again unchanged. A monitor that does not show its
//! frames is left off, and lit again a few times after a pause, because a
//! link that did not train at the plug can train on a later try.

use std::collections::{BTreeMap, BTreeSet};
use std::time::{Duration, Instant};

use tracing::{info, warn};

/// Built-in panels share the lid with the keyboard deck.
pub(super) fn is_internal_panel(name: &str) -> bool {
    name.starts_with("DSI-") || name.starts_with("eDP-") || name.starts_with("LVDS-")
}

/// Whether connecting `name` turns the built-in panels off when the user
/// keeps the phone's screen off beside a monitor. This is the single
/// predicate for it, and today every connector that is not a built-in panel
/// counts as a monitor the user can work at. `select_outputs` only ever sees
/// connected KMS connectors, so an output that reaches the topology another
/// way never covers the panels. A connector that shows nothing to the user
/// and must not darken the phone has to be left out here.
pub(super) fn covers_internal_panels(name: &str) -> bool {
    !is_internal_panel(name)
}

/// Whether the built-in panel `name`, unlit until now, waits before it lights
/// in a topology that no longer shows a monitor. With the phone's screen kept
/// off beside a monitor, the panel lights only because the monitor's
/// connector went away, and a monitor the user turned off may drop its
/// connector while it sleeps. The panel then waits, as the monitor does,
/// until the monitor wakes or its removal is final.
pub(super) fn panel_waits_for_monitor_removal(
    name: &str,
    phone_screen_with_monitor: bool,
    lit: bool,
) -> bool {
    !phone_screen_with_monitor && is_internal_panel(name) && !lit
}

/// Whether a session that started with the mobile shell has built-in panels
/// connected and none of them among the `lit` outputs. Its built-in panels
/// are then dark by this policy, though the machine is still a phone.
pub(super) fn phone_panel_unlit<'a>(
    mobile_profile: bool,
    connected_panels: &[String],
    lit: impl IntoIterator<Item = &'a str>,
) -> bool {
    mobile_profile && !connected_panels.is_empty() && !lit.into_iter().any(is_internal_panel)
}

/// The transient state that can turn the built-in panels off.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct PanelCover<'a> {
    pub(super) lid_closed: bool,
    /// `power.phoneScreenWithMonitor`: whether the panels stay lit beside
    /// an external output.
    pub(super) phone_screen_with_monitor: bool,
    /// Which monitors have shown a frame. Only those cover the panels.
    pub(super) monitors: &'a MonitorChecks,
}

impl PanelCover<'_> {
    /// What covers the panels among the `connected` outputs, if anything.
    /// The lid comes first: a closed lid covers them with or without a
    /// monitor. A monitor covers them once it has shown a frame.
    fn reason(self, connected: &[&str]) -> Option<CoverReason> {
        if self.lid_closed {
            Some(CoverReason::Lid)
        } else if !self.phone_screen_with_monitor
            && connected
                .iter()
                .any(|name| covers_internal_panels(name) && self.monitors.shown(name))
        {
            Some(CoverReason::Monitor)
        } else {
            None
        }
    }
}

/// Page flips in a row without a scanout time after which a monitor counts
/// as failed. A wake or a new mode can leave one such flip on a working
/// link; a link that did not train leaves every flip without one.
const UNTIMED_FLIPS_BEFORE_FAILURE: u32 = 8;

/// How long a monitor that does not show its frames stays off before it is
/// lit again. A retimer in a dock can still be starting when the monitor
/// connects; a link that did not train then can train a few seconds later.
pub(super) const MONITOR_RETRY_DELAY: Duration = Duration::from_secs(3);

/// How many times a monitor that does not show its frames is lit again
/// before it stays off until it is connected again.
const MONITOR_RETRIES: u32 = 2;

/// How a page flip on a monitor went.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum MonitorFlip {
    /// KMS gave the flip a physical scanout time: the frame reached the
    /// monitor.
    Timed,
    /// The flip completed without a physical scanout time, as it does
    /// when the link did not train and the monitor never shows the frame.
    Untimed,
    /// The flip never completed and presentation stalled.
    Stalled,
}

/// What a monitor has shown since it connected.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum MonitorCheck {
    /// No frame has shown yet, after `retries` earlier tries.
    Waiting { untimed: u32, retries: u32 },
    /// A frame has shown.
    Shown { untimed: u32 },
    /// Its frames never showed or stopped showing. It stays off until
    /// `until`, then is lit again.
    Resting { retries: u32, until: Instant },
    /// Its frames did not show after the last retry either. It stays off
    /// until it is connected again.
    Failed,
}

/// A change in what a monitor shows.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum MonitorChange {
    /// It showed its first frame.
    Shown,
    /// Its frames never showed or stopped showing. It is off until
    /// `MONITOR_RETRY_DELAY` has passed.
    Resting,
    /// Its frames did not show after the last retry. It is off until it is
    /// connected again.
    Failed,
}

/// Which connected monitors have shown a frame since they connected.
///
/// Only such a monitor covers the built-in panels. A monitor whose link
/// never trained, or whose frames stopped, must not leave the phone with no
/// lit screen, so the panels stay lit until the monitor shows a frame, and
/// light again when its frames stop. Such a monitor is also left off, so no
/// more frames go to a link that does not carry them, and lit again after
/// `MONITOR_RETRY_DELAY`, at most `MONITOR_RETRIES` times. After that it
/// stays off and covers nothing until it reconnects.
#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub(super) struct MonitorChecks {
    checks: BTreeMap<String, MonitorCheck>,
}

impl MonitorChecks {
    /// Whether `name` has shown a frame and has not failed since.
    pub(super) fn shown(&self, name: &str) -> bool {
        matches!(self.checks.get(name), Some(MonitorCheck::Shown { .. }))
    }

    /// Whether `name` is left off because its frames do not show.
    pub(super) fn dark(&self, name: &str) -> bool {
        matches!(
            self.checks.get(name),
            Some(MonitorCheck::Resting { .. } | MonitorCheck::Failed)
        )
    }

    /// Records a page flip on `name` at `now`, and returns the change it
    /// made. Flips that complete on a monitor already left off change
    /// nothing.
    pub(super) fn record(
        &mut self,
        name: &str,
        flip: MonitorFlip,
        now: Instant,
    ) -> Option<MonitorChange> {
        if !covers_internal_panels(name) {
            return None;
        }
        let waiting = MonitorCheck::Waiting {
            untimed: 0,
            retries: 0,
        };
        let previous = self.checks.get(name).copied().unwrap_or(waiting);
        let failed = |retries: u32| {
            if retries < MONITOR_RETRIES {
                MonitorCheck::Resting {
                    retries,
                    until: now + MONITOR_RETRY_DELAY,
                }
            } else {
                MonitorCheck::Failed
            }
        };
        let next = match (previous, flip) {
            (MonitorCheck::Resting { .. } | MonitorCheck::Failed, _) => previous,
            (MonitorCheck::Waiting { retries, .. }, MonitorFlip::Stalled) => failed(retries),
            (MonitorCheck::Shown { .. }, MonitorFlip::Stalled) => failed(0),
            (_, MonitorFlip::Timed) => MonitorCheck::Shown { untimed: 0 },
            (MonitorCheck::Waiting { untimed, retries }, MonitorFlip::Untimed) => {
                if untimed + 1 >= UNTIMED_FLIPS_BEFORE_FAILURE {
                    failed(retries)
                } else {
                    MonitorCheck::Waiting {
                        untimed: untimed + 1,
                        retries,
                    }
                }
            }
            (MonitorCheck::Shown { untimed }, MonitorFlip::Untimed) => {
                if untimed + 1 >= UNTIMED_FLIPS_BEFORE_FAILURE {
                    failed(0)
                } else {
                    MonitorCheck::Shown {
                        untimed: untimed + 1,
                    }
                }
            }
        };
        if next == previous {
            return None;
        }
        self.checks.insert(name.to_owned(), next);
        match (previous, next) {
            (MonitorCheck::Waiting { .. }, MonitorCheck::Shown { .. }) => {
                Some(MonitorChange::Shown)
            }
            (_, MonitorCheck::Resting { .. }) => Some(MonitorChange::Resting),
            (_, MonitorCheck::Failed) => Some(MonitorChange::Failed),
            _ => None,
        }
    }

    /// Lights again the monitors whose pause ended by `now`: they wait for
    /// their first frame once more. Returns their names.
    pub(super) fn retry_due(&mut self, now: Instant) -> Vec<String> {
        let mut retried = Vec::new();
        for (name, check) in &mut self.checks {
            let MonitorCheck::Resting { retries, until } = *check else {
                continue;
            };
            if now >= until {
                *check = MonitorCheck::Waiting {
                    untimed: 0,
                    retries: retries + 1,
                };
                retried.push(name.clone());
            }
        }
        retried
    }

    /// Shortens `timeout` so the event loop wakes when the next pause ends.
    pub(super) fn limit_dispatch_timeout(&self, now: Instant, timeout: Duration) -> Duration {
        self.checks
            .values()
            .filter_map(|check| match check {
                MonitorCheck::Resting { until, .. } => Some(*until),
                _ => None,
            })
            .min()
            .map_or(timeout, |until| {
                timeout.min(until.saturating_duration_since(now))
            })
    }

    /// Forgets the monitors that are no longer connected, so one that
    /// connects again starts waiting for its first frame.
    pub(super) fn retain_connected(&mut self, connected: impl Fn(&str) -> bool) {
        self.checks.retain(|name, _| connected(name));
    }
}

/// Why the built-in panels are off.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum CoverReason {
    /// The lid is closed.
    Lid,
    /// A monitor is connected and the user keeps the phone's screen off
    /// beside it.
    Monitor,
}

/// How the lit outputs relate to the saved preferences.
#[derive(Clone, Debug, Eq, PartialEq)]
pub(super) enum OutputPolicy {
    /// The saved preferences decide every lit output.
    Preferred,
    /// The lid or a monitor covers these built-in panels while another
    /// preferred output stays lit.
    Clamshell {
        covered: Vec<String>,
        reason: CoverReason,
    },
    /// The saved preferences disable every connected output, so this one
    /// stays lit until a preferred output returns.
    Fallback { output: String },
    /// The saved preferences disable every connected output, and the closed
    /// lid covers each remaining candidate.
    Covered,
}

impl OutputPolicy {
    /// Whether this policy, rather than the connector and the saved
    /// preferences, decides if `output` is lit.
    pub(super) fn overrides(&self, output: &str) -> bool {
        match self {
            Self::Clamshell { covered, .. } => covered.iter().any(|name| name == output),
            Self::Fallback { output: fallback } => fallback == output,
            Self::Preferred | Self::Covered => false,
        }
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub(super) struct OutputSelection {
    pub(super) lit: BTreeSet<String>,
    /// Connected outputs left off, in connector order.
    pub(super) unlit: Vec<String>,
    pub(super) policy: OutputPolicy,
}

impl OutputSelection {
    /// The connected built-in panels, lit or not, in name order.
    pub(super) fn connected_panels(&self) -> Vec<String> {
        let mut panels = self
            .lit
            .iter()
            .chain(&self.unlit)
            .filter(|name| is_internal_panel(name))
            .cloned()
            .collect::<Vec<_>>();
        panels.sort();
        panels
    }
}

/// Chooses which `connected` outputs are lit.
///
/// Preferred outputs are lit, except monitors left off because their frames
/// do not show (`MonitorChecks::dark`), and built-in panels that the lid or a
/// monitor covers while another preferred output stays lit. A monitor
/// covers them only while it is preferred and has shown a frame. When the
/// preferences disable every connected output, one output is lit anyway. A
/// built-in panel the user can see comes first, because a disabled external
/// output may be a switched-off TV, a projector, or a capture device. Any
/// external output comes next, and always first when the panels are covered.
/// A panel under a closed lid is never chosen; nothing is lit until the lid
/// opens or another output appears.
pub(super) fn select_outputs<'a>(
    connected: impl IntoIterator<Item = &'a str>,
    disabled: &BTreeSet<String>,
    cover: PanelCover<'_>,
) -> OutputSelection {
    let connected = connected.into_iter().collect::<Vec<_>>();
    let preferred = connected
        .iter()
        .copied()
        .filter(|name| !disabled.contains(*name) && !cover.monitors.dark(name))
        .collect::<Vec<_>>();

    let (lit, policy) = if preferred.is_empty() {
        let reason = cover.reason(&connected);
        let visible_panel = connected
            .iter()
            .find(|name| is_internal_panel(name) && reason.is_none());
        let external = connected
            .iter()
            .find(|name| !is_internal_panel(name) && !cover.monitors.dark(name));
        match visible_panel.or(external) {
            Some(output) => (
                vec![*output],
                OutputPolicy::Fallback {
                    output: (*output).to_owned(),
                },
            ),
            None if connected.is_empty() => (Vec::new(), OutputPolicy::Preferred),
            None => (Vec::new(), OutputPolicy::Covered),
        }
    } else {
        // Only a monitor that stays lit can take the panels' place.
        let reason = cover.reason(&preferred);
        let covered = preferred
            .iter()
            .copied()
            .filter(|name| reason.is_some() && is_internal_panel(name))
            .collect::<Vec<_>>();
        match reason {
            Some(reason) if !covered.is_empty() && covered.len() < preferred.len() => {
                let lit = preferred
                    .into_iter()
                    .filter(|name| !covered.contains(name))
                    .collect();
                let covered = covered.into_iter().map(str::to_owned).collect();
                (lit, OutputPolicy::Clamshell { covered, reason })
            }
            _ => (preferred, OutputPolicy::Preferred),
        }
    };

    let lit = lit.into_iter().map(str::to_owned).collect::<BTreeSet<_>>();
    let unlit = connected
        .into_iter()
        .filter(|name| !lit.contains(*name))
        .map(str::to_owned)
        .collect();
    OutputSelection { lit, unlit, policy }
}

/// Updates the saved preferences so that they light the `requested` outputs.
///
/// Settings submits the outputs it shows as lit. That list includes a
/// fallback output and leaves out panels under the closed lid, so copying it
/// would save those transient states as preferences. A preference changes
/// only where the current preferences would not light the submitted layout.
/// The comparison repeats because one change can end a fallback or a
/// clamshell. A panel that the closed lid or a monitor covers stays unlit
/// whatever its preference.
pub(super) fn reconcile_disabled_outputs(
    connected: &[&str],
    disabled: &BTreeSet<String>,
    cover: PanelCover<'_>,
    requested: impl Fn(&str) -> bool,
) -> BTreeSet<String> {
    let mut disabled = disabled.clone();
    // Each pass only moves preferences to their requested value, so every
    // preference changes at most once and the loop ends.
    loop {
        let lit = select_outputs(connected.iter().copied(), &disabled, cover).lit;
        let mut changed = false;
        for &name in connected {
            let wanted = requested(name);
            if wanted == lit.contains(name) {
                continue;
            }
            changed |= if wanted {
                disabled.remove(name)
            } else {
                disabled.insert(name.to_owned())
            };
        }
        if !changed {
            return disabled;
        }
    }
}

/// Reports each change of the display policy once, instead of on every
/// connector rescan.
#[derive(Debug, Default)]
pub(super) struct OutputPolicyJournal {
    reported: Option<OutputSelection>,
}

impl OutputPolicyJournal {
    pub(super) fn record(&mut self, selection: &OutputSelection) {
        let previous = self.reported.replace(selection.clone());
        let previous = previous.as_ref();
        if previous.is_some_and(|previous| {
            previous.policy == selection.policy && previous.unlit == selection.unlit
        }) {
            return;
        }
        match &selection.policy {
            OutputPolicy::Preferred => {
                if previous.is_some_and(|previous| previous.policy != OutputPolicy::Preferred) {
                    info!("the saved display preferences apply again");
                }
                if !selection.unlit.is_empty() {
                    info!(
                        off = ?selection.unlit,
                        "leaving connected displays off as the saved preferences ask"
                    );
                }
            }
            OutputPolicy::Clamshell {
                covered,
                reason: CoverReason::Lid,
            } => info!(
                ?covered,
                "the lid is closed; turning off the built-in panel while another display stays on"
            ),
            OutputPolicy::Clamshell {
                covered,
                reason: CoverReason::Monitor,
            } => info!(
                ?covered,
                "a monitor is connected and the phone screen is set to stay off beside it; \
                 turning off the built-in panel"
            ),
            OutputPolicy::Fallback { output } => warn!(
                output,
                "the saved preferences turn off every connected display; \
                 keeping this one on until a preferred display returns"
            ),
            OutputPolicy::Covered => warn!(
                off = ?selection.unlit,
                "the saved preferences turn off every connected display and the lid \
                 covers the built-in panel; waiting for the lid to open or another display"
            ),
        }
    }
}

#[cfg(test)]
#[path = "output_policy/tests.rs"]
mod tests;

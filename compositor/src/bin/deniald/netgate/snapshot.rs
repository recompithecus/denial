use std::collections::{BTreeMap, BTreeSet};

pub(super) type Apps = BTreeMap<String, String>;

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Scene {
    pub active: bool,
    pub windows: Vec<Window>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Window {
    pub id: u64,
    pub pid: Option<i32>,
    pub app: String,
    pub visible: bool,
}

#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct Report {
    pub apps: Apps,
    pub visible: BTreeSet<String>,
}

pub(super) fn desktop(id: &str) -> Option<String> {
    let id = id.trim();
    if id.is_empty() || id.contains('/') || id.chars().any(char::is_control) {
        return None;
    }
    Some(if id.ends_with(".desktop") {
        id.to_owned()
    } else {
        format!("{id}.desktop")
    })
}

// Only the first two levels below the user's app.slice are filterable.
// Never register a shared slice, login session or the compositor itself.
pub(super) fn relative(group: &str, prefix: &str) -> Option<String> {
    let path = group.strip_prefix(prefix)?;
    let mut parts = path.split('/');
    let first = parts.next()?;
    let leaf = if first.ends_with(".slice") {
        parts.next()?
    } else {
        first
    };
    if !(leaf.ends_with(".scope") || leaf.ends_with(".service")) || leaf.starts_with("deniald.") {
        return None;
    }
    Some(if first == leaf {
        first.to_owned()
    } else {
        format!("{first}/{leaf}")
    })
}

pub(super) fn flatpak(unit: &str) -> Option<String> {
    let (id, _) = unit
        .strip_prefix("app-flatpak-")?
        .strip_suffix(".scope")?
        .rsplit_once('-')?;
    desktop(&id.replace("\\x2d", "-"))
}

/// Keep all scopes registered for counting and limits. Visibility follows
/// every sampled window, not keyboard focus. Lock, dark and seat loss clear it.
impl Scene {
    pub(crate) fn overlay(&mut self, previous: &Scene) {
        for window in &mut self.windows {
            window.visible |= previous
                .windows
                .iter()
                .any(|w| w.id == window.id && w.visible);
        }
    }
}

pub(super) fn build(
    scene: &Scene,
    mut apps: Apps,
    mut resolve: impl FnMut(i32) -> (Option<String>, bool),
) -> Report {
    let mut visible = BTreeSet::new();
    for window in &scene.windows {
        let (path, android) = window.pid.map(&mut resolve).unwrap_or_default();
        let id = if android {
            Some("droidloom.desktop".to_owned())
        } else {
            path.as_ref()
                .and_then(|p| apps.get(p))
                .cloned()
                .or_else(|| desktop(&window.app))
        };
        let Some(id) = id else { continue };
        if let Some(path) = path {
            apps.insert(path, id.clone());
        }
        if scene.active && window.visible {
            visible.insert(id);
        }
    }
    Report { apps, visible }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scene() -> Scene {
        Scene {
            active: true,
            windows: vec![
                Window {
                    id: 1,
                    pid: Some(10),
                    app: "alias".into(),
                    visible: true,
                },
                Window {
                    id: 2,
                    pid: Some(20),
                    app: "mail".into(),
                    visible: false,
                },
            ],
        }
    }

    fn snapshot(s: &Scene) -> Report {
        build(
            s,
            Apps::from([
                ("denial-web-10.scope".into(), "my-web.desktop".into()),
                ("denial-web-10-2.scope".into(), "my-web.desktop".into()),
            ]),
            |pid| {
                (
                    Some(
                        if pid == 10 {
                            "denial-web-10.scope"
                        } else {
                            "external.scope"
                        }
                        .into(),
                    ),
                    false,
                )
            },
        )
    }

    #[test]
    fn exact_launch_id_covers_children_and_external_pid() {
        let report = snapshot(&scene());
        assert_eq!(report.visible, BTreeSet::from(["my-web.desktop".into()]));
        assert_eq!(report.apps["denial-web-10-2.scope"], "my-web.desktop");
        assert_eq!(report.apps["external.scope"], "mail.desktop");
    }

    #[test]
    fn registered_id_wins_over_alias_and_missing_pid_keeps_window_id() {
        let mut s = scene();
        s.windows[1].pid = None;
        s.windows[1].visible = true;
        let report = snapshot(&s);
        assert_eq!(
            report.visible,
            BTreeSet::from(["my-web.desktop".into(), "mail.desktop".into()])
        );
        assert!(!report.apps.contains_key("external.scope"));
    }

    #[test]
    fn overlay_split_and_screen_off() {
        let mut s = scene();
        s.windows[1].visible = true;
        let split = snapshot(&s);
        assert_eq!(
            split.visible,
            BTreeSet::from(["my-web.desktop".into(), "mail.desktop".into()])
        );
        assert_eq!(split.apps.len(), 3);
        let previous = s.clone();
        for window in &mut s.windows {
            window.visible = false;
        }
        s.overlay(&previous);
        assert_eq!(snapshot(&s), split);
        s.active = false;
        let dark = snapshot(&s);
        assert!(dark.visible.is_empty());
        assert_eq!(dark.apps, split.apps);
    }

    #[test]
    fn flatpak_and_android() {
        let unit = "app-flatpak-org.my\\x2dapp-123.scope";
        assert_eq!(flatpak(unit).as_deref(), Some("org.my-app.desktop"));
        let path = format!("apps/nested.slice/{unit}/child");
        assert_eq!(
            relative(&path, "apps/"),
            Some(format!("nested.slice/{unit}"))
        );
        assert_eq!(relative("other/app.scope", "apps/"), None);
        let report = build(&scene(), Apps::new(), |_| {
            (Some("droidloom.service".into()), true)
        });
        assert_eq!(report.visible, BTreeSet::from(["droidloom.desktop".into()]));
        assert_eq!(report.apps.len(), 1);
    }
}

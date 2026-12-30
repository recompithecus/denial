use std::collections::{BTreeMap, BTreeSet};

pub(super) type Apps = BTreeMap<String, String>;

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Scene {
    pub active: bool,
    pub focus: Option<u64>,
    pub windows: Vec<Window>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Window {
    pub id: u64,
    pub pid: i32,
    pub app: String,
    pub visible: bool,
}

#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct Report {
    pub apps: Apps,
    pub focused: String,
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

/// A visible focused window is in front. If the keyboard or shade takes
/// focus, keep the previous app while visible, or the sole visible app.
/// Policy1 allows one name: leave other visible apps out of the block list
/// in split view. Lock, seat loss and display off put all apps behind.
pub(super) fn build(
    scene: &Scene,
    previous: &str,
    mut apps: Apps,
    mut resolve: impl FnMut(i32) -> (Option<String>, bool),
) -> Report {
    let mut visible = BTreeSet::new();
    let mut focused = String::new();
    for window in &scene.windows {
        let (path, android) = resolve(window.pid);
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
            if Some(window.id) == scene.focus {
                focused.clone_from(&id);
            }
            visible.insert(id);
        }
    }
    if focused.is_empty() {
        if visible.contains(previous) {
            focused = previous.to_owned();
        } else if visible.len() == 1 {
            focused = visible.pop_first().unwrap_or_default();
        }
    }
    apps.retain(|_, app| *app == focused || !visible.contains(app));
    Report { apps, focused }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scene() -> Scene {
        Scene {
            active: true,
            focus: Some(1),
            windows: vec![
                Window {
                    id: 1,
                    pid: 10,
                    app: "alias".into(),
                    visible: true,
                },
                Window {
                    id: 2,
                    pid: 20,
                    app: "mail".into(),
                    visible: false,
                },
            ],
        }
    }

    fn snapshot(s: &Scene, previous: &str) -> Report {
        build(
            s,
            previous,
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
        let report = snapshot(&scene(), "");
        assert_eq!(report.focused, "my-web.desktop");
        assert_eq!(report.apps["denial-web-10-2.scope"], report.focused);
        assert_eq!(report.apps["external.scope"], "mail.desktop");
    }

    #[test]
    fn overlay_split_and_screen_off() {
        let mut s = scene();
        s.windows[1].visible = true;
        s.focus = None;
        let overlay = snapshot(&s, "mail.desktop");
        assert_eq!(overlay.focused, "mail.desktop");
        assert_eq!(overlay.apps.len(), 1);
        s.focus = Some(1);
        assert!(
            !snapshot(&s, "mail.desktop")
                .apps
                .contains_key("external.scope")
        );
        s.active = false;
        let dark = snapshot(&s, "mail.desktop");
        assert!(dark.focused.is_empty());
        assert_eq!(dark.apps.len(), 3);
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
        let report = build(&scene(), "", Apps::new(), |_| {
            (Some("droidloom.service".into()), true)
        });
        assert_eq!(report.focused, "droidloom.desktop");
        assert_eq!(report.apps.len(), 1);
    }
}

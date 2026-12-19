//! A phone split is a presentation, not a placement in the desktop layout.
//! Only settled ratios cross the wire. The shell animates the old buffers.
use super::*;

const DIVIDER: i32 = 10;
// Input window flag bits (protocol/denial.fbs); bit 3 is shared touch.
const FIRST: u32 = 1 << 4;
const SECOND: u32 = 1 << 5;
const LOWER_FOCUSED: u32 = 1 << 6;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct PhoneSplit {
    first: u64,
    second: u64,
    share: u32,
    lower_focused: bool,
}

#[derive(Clone, Copy, Debug)]
pub(super) struct Pane {
    pub frame: Rectangle<i32, Logical>,
    pub top: u32,
    pub bottom: u32,
    pub overlap: u32,
}

impl PhoneSplit {
    fn read(layout: &InputLayoutSnapshot) -> Option<Self> {
        let root = |side| {
            layout.windows.iter().find(|window| {
                window.object_id == window.surface_id
                    && window.flags & (FIRST | SECOND) == side
                    && window.geometry_locked()
            })
        };
        let first = root(FIRST)?;
        let second = root(SECOND)?;
        let share = first.flags >> 16;
        (first.object_id != second.object_id && (1..10000).contains(&share)).then_some(Self {
            first: first.object_id,
            second: second.object_id,
            share,
            lower_focused: first.flags & LOWER_FOCUSED != 0,
        })
    }

    fn contains(self, id: u64) -> bool {
        id == self.first || id == self.second
    }

    fn pane(
        self,
        mobile: bool,
        id: u64,
        mut frame: Rectangle<i32, Logical>,
        keyboard: u32,
    ) -> Option<Pane> {
        if !mobile || !self.contains(id) {
            return None;
        }
        let across = frame.size.w > frame.size.h;
        let length = frame.size.w.max(frame.size.h);
        if length <= DIVIDER + 1 {
            return None;
        }
        let room = length - DIVIDER;
        let first = ((i64::from(room) * i64::from(self.share) + 5000) / 10000) as i32;
        let first = first.clamp(1, room - 1);
        let second = id == self.second;
        let start = if second { first + DIVIDER } else { 0 };
        let size = if second { room - first } else { first };
        let below = if across || second { 0 } else { length - first };
        let lift = if !across && self.lower_focused {
            (first as u32 * 7 / 10).min(keyboard)
        } else {
            0
        };
        if across {
            frame.loc.x += start;
            frame.size.w = size;
        } else {
            frame.loc.y += start;
            frame.size.h = size;
        }
        Some(Pane {
            frame,
            top: if across || !second {
                MOBILE_STATUS_INSET as u32
            } else {
                0
            },
            bottom: if across || second {
                MOBILE_HOME_INSET
            } else {
                0
            },
            overlap: (keyboard - lift)
                .saturating_sub(below as u32)
                .min(frame.size.h as u32),
        })
    }
}

impl WaylandFrontend {
    pub(super) fn phone_pane(&self, root: &WlSurface) -> Option<Pane> {
        let pair = self.phone_split?;
        let id = self.surface_id(root)?;
        if !self.mobile_shell || !pair.contains(id) || !self.surface_on_phone(root) {
            return None;
        }
        let output = self.phone_output()?.logical_geometry;
        pair.pane(self.mobile_shell, id, output, self.keyboard_insets.height)
    }

    /// A desktop snapshot has no opinion about the phone's pair. In particular,
    /// never configure a desktop window just because the shell changed scenes.
    pub(crate) fn update_phone_split(&mut self, layout: &InputLayoutSnapshot) -> bool {
        if layout.mobile_presentation() != Some(true) {
            return false;
        }
        let next = PhoneSplit::read(layout).filter(|pair| {
            [pair.first, pair.second]
                .iter()
                .all(|&id| self.window_for_id(id).is_some())
        });
        if self.phone_split == next {
            return false;
        }
        let previous = std::mem::replace(&mut self.phone_split, next);
        // set_mobile_presentation will configure every window on the way back.
        if !self.mobile_shell {
            return false;
        }
        let mut ids = Vec::new();
        for pair in previous.into_iter().chain(next) {
            for id in [pair.first, pair.second] {
                if !ids.contains(&id)
                    && let Some(window) = self.window_for_id(id)
                {
                    ids.push(id);
                    self.configure_mobile_window(&window);
                }
            }
        }
        self.send_keyboard_insets(0);
        self.refresh_keyboard_resize();
        self.send_system_insets();
        self.client_input_route_cache = None;
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const PAIR: PhoneSplit = PhoneSplit {
        first: 9,
        second: 3,
        share: 5000,
        lower_focused: true,
    };
    fn panel(w: i32, h: i32) -> Rectangle<i32, Logical> {
        Rectangle::new((23, 42).into(), (w, h).into())
    }
    #[test]
    fn desktop_ignores_split_and_phone_resumes_at_same_ratio() {
        let pair = PhoneSplit {
            share: 3115,
            ..PAIR
        };
        let output = panel(405, 896);
        let before = pair.pane(true, 9, output, 0).unwrap().frame;
        assert_eq!(before, panel(405, 276));
        for id in [9, 3, 5] {
            assert!(pair.pane(false, id, output, 300).is_none());
        }
        assert_eq!(before, pair.pane(true, 9, output, 0).unwrap().frame);
        assert!(pair.pane(true, 5, output, 0).is_none());
    }
    #[test]
    fn portrait_insets_follow_edges_and_keyboard_overlap_after_lift() {
        let a = PAIR.pane(true, 9, panel(405, 896), 397).unwrap();
        let b = PAIR.pane(true, 3, panel(405, 896), 397).unwrap();
        assert_eq!((a.top, a.bottom, a.overlap), (48, 0, 0));
        assert_eq!((b.top, b.bottom, b.overlap), (0, 24, 87));
        assert_eq!(
            (a.frame.size.h, b.frame.loc.y, b.frame.size.h),
            (443, 495, 443)
        );
    }
    #[test]
    fn landscape_has_both_bars_and_no_keyboard_lift() {
        let a = PAIR.pane(true, 9, panel(895, 405), 238).unwrap();
        let b = PAIR.pane(true, 3, panel(895, 405), 238).unwrap();
        assert_eq!(
            (a.frame.size.w, b.frame.loc.x, b.frame.size.w),
            (443, 476, 442)
        );
        for pane in [a, b] {
            assert_eq!((pane.top, pane.bottom, pane.overlap), (48, 24, 238));
        }
    }
}

use super::*;

const DARK: u32 = 0xff1a_1917;
const LIGHT: u32 = 0xfffa_fafa;

fn window(id: u64) -> wire::WindowDescription {
    wire::WindowDescription {
        surface_width: 412.0,
        surface_height: 892.0,
        ..wire::tests::scene_window(id)
    }
}

/// The scheduler on a phone, and what each image shows.
struct Phone {
    ink: StatusInk,
    windows: Vec<wire::WindowDescription>,
    versions: HashMap<i64, u64>,
    now: Instant,
}

impl Phone {
    fn new(windows: Vec<wire::WindowDescription>) -> Self {
        let mut phone = Self {
            ink: StatusInk::new(true),
            versions: windows
                .iter()
                .map(|window| (window.texture_id as i64, 1))
                .collect(),
            windows,
            now: Instant::now(),
        };
        phone.ink.set_mobile(true, &phone.windows);
        phone
    }

    fn step(&mut self) -> Step {
        let versions = &self.versions;
        self.ink
            .step(self.now, |texture| versions.get(&texture).copied())
    }

    fn wait(&mut self, time: Duration) {
        self.now += time;
    }

    /// Runs the read that is due, answered with `color`.
    fn read(&mut self, texture_id: i64, color: u32) -> Option<u64> {
        assert_eq!(self.step(), Step::Draw(texture_id));
        self.wait(READ_DELAY);
        assert_eq!(self.step(), Step::Read);
        self.ink.receive(StatusSample::Read(Some(color)), self.now)
    }

    fn published(&mut self) -> Vec<Option<u32>> {
        self.ink.publish(&mut self.windows);
        self.windows
            .iter()
            .map(|window| window.status_color)
            .collect()
    }
}

#[test]
fn a_dark_and_a_light_app_each_publish_their_colour() {
    for color in [DARK, LIGHT] {
        let mut phone = Phone::new(vec![window(1)]);
        assert_eq!(phone.published(), [None]);
        assert_eq!(phone.read(1, color), Some(1));
        assert_eq!(phone.published(), [Some(color)]);
    }
}

#[test]
fn a_still_screen_reads_nothing_and_does_not_wake() {
    let mut phone = Phone::new(vec![window(1)]);
    phone.read(1, DARK);
    phone.wait(INTERVAL * 4);
    assert_eq!(phone.step(), Step::Nothing);
    assert_eq!(phone.ink.deadline(), None);
}

#[test]
fn no_open_window_reads_nothing() {
    let mut minimized = window(1);
    minimized.minimized = true;
    for windows in [vec![], vec![minimized]] {
        let mut phone = Phone::new(windows);
        assert_eq!(phone.step(), Step::Nothing);
        assert_eq!(phone.ink.deadline(), None);
        assert!(phone.published().iter().all(Option::is_none));
    }
}

#[test]
fn an_app_switch_finds_each_windows_own_colour() {
    let mut phone = Phone::new(vec![window(1), window(2)]);
    phone.versions.remove(&2);
    phone.read(1, DARK);
    assert_eq!(phone.published(), [Some(DARK), None]);

    // The other app is drawn for the first time: no wait for the interval.
    phone.versions.insert(2, 1);
    assert_eq!(phone.read(2, LIGHT), Some(2));
    assert_eq!(phone.published(), [Some(DARK), Some(LIGHT)]);

    // Going back needs no new read.
    phone.windows.swap(0, 1);
    assert_eq!(phone.published(), [Some(LIGHT), Some(DARK)]);
    assert_eq!(phone.step(), Step::Nothing);

    // A window that closes takes its colour with it.
    phone.windows.remove(0);
    phone.published();
    phone.windows.push(window(2));
    assert_eq!(phone.published(), [Some(DARK), None]);
}

#[test]
fn an_animating_app_is_read_once_per_interval_and_once_after_it_stops() {
    let mut phone = Phone::new(vec![window(1)]);
    let start = phone.now;
    let mut draws = Vec::new();
    // 120 changes a second for one second.
    for frame in 0..120 {
        phone.now = start + Duration::from_micros(8_333 * frame);
        phone.versions.insert(1, frame + 1);
        match phone.step() {
            Step::Draw(_) => draws.push(phone.now),
            Step::Read => {
                phone.ink.receive(StatusSample::Read(Some(DARK)), phone.now);
            }
            Step::Nothing => {}
        }
    }
    assert_eq!(draws.len(), 4);
    assert!(draws.windows(2).all(|pair| pair[1] - pair[0] >= INTERVAL));

    // The last change is read though no frame follows it.
    phone.step();
    let due = phone.ink.deadline().expect("a wake for the last change");
    phone.now = due;
    assert_eq!(phone.read(1, LIGHT), Some(1));
    assert_eq!(phone.step(), Step::Nothing);
    assert_eq!(phone.ink.deadline(), None);
}

#[test]
fn a_near_colour_is_not_published_again() {
    let mut phone = Phone::new(vec![window(1)]);
    phone.read(1, 0xff10_1010);
    for (version, color, changed) in [(2, 0xff17_1017, None), (3, 0xff18_1010, Some(1))] {
        phone.wait(INTERVAL);
        phone.versions.insert(1, version);
        assert_eq!(phone.read(1, color), changed, "{color:#x}");
    }
}

#[test]
fn a_busy_gpu_is_asked_again_and_a_failed_read_keeps_the_colour() {
    let mut phone = Phone::new(vec![window(1)]);
    phone.read(1, DARK);
    phone.wait(INTERVAL);
    phone.versions.insert(1, 2);
    assert_eq!(phone.step(), Step::Draw(1));
    phone.wait(READ_DELAY);
    assert_eq!(phone.step(), Step::Read);
    // Nothing more is asked while the raster thread looks.
    phone.wait(INTERVAL);
    assert_eq!(phone.step(), Step::Nothing);
    assert_eq!(phone.ink.deadline(), None);
    phone.ink.receive(StatusSample::Pending, phone.now);
    assert_eq!(phone.step(), Step::Nothing);
    assert_eq!(phone.ink.deadline(), Some(phone.now + READ_DELAY));
    phone.wait(READ_DELAY);
    assert_eq!(phone.step(), Step::Read);
    assert_eq!(phone.ink.receive(StatusSample::Read(None), phone.now), None);
    assert_eq!(phone.published(), [Some(DARK)]);
}

#[test]
fn a_window_that_closes_during_its_read_is_dropped() {
    let mut phone = Phone::new(vec![window(1), window(2)]);
    phone.versions.remove(&2);
    assert_eq!(phone.step(), Step::Draw(1));
    phone.windows.remove(0);
    phone.published();
    let sample = StatusSample::Read(Some(DARK));
    assert_eq!(phone.ink.receive(sample, phone.now), None);
    assert_eq!(phone.published(), [None]);
}

#[test]
fn stagecraft_and_the_desktop_read_nothing() {
    let windows = vec![window(1)];
    let mut vulkan = Phone::new(windows.clone());
    vulkan.ink = StatusInk::new(false);
    vulkan.ink.set_mobile(true, &windows);
    let mut desktop = Phone::new(windows.clone());
    desktop.read(1, DARK);
    desktop.ink.set_mobile(false, &windows);
    for mut host in [vulkan, desktop] {
        assert_eq!(host.published(), [None]);
        assert_eq!(host.step(), Step::Nothing);
        assert_eq!(host.ink.deadline(), None);
    }
}

#[test]
fn the_image_at_the_top_left_corner_is_the_one_under_the_bar() {
    let mut app = window(1);
    assert_eq!(status_texture(&app), Some(1));

    // A root without pixels under a child that fills the window.
    let mut child = wire::tests::scene_surface(7);
    child.surface_width = 412.0;
    child.surface_height = 892.0;
    // A panel lower down, and a popup, both above it.
    let mut panel = child.clone();
    panel.texture_id = 8;
    panel.surface_y = 100.0;
    panel.composition_order = 1;
    let mut popup = child.clone();
    popup.texture_id = 9;
    popup.popup_root_surface_id = 9;
    popup.composition_order = 2;
    app.texture_id = 0;
    app.surfaces = vec![child, panel, popup];
    assert_eq!(status_texture(&app), Some(7));

    app.client_texture = Some(wire::ClientTextureDescription {
        texture_id: 1 << 62,
        width: 412,
        height: 892,
        source_width: 412.0,
        source_height: 892.0,
    });
    assert_eq!(status_texture(&app), Some(1 << 62));

    app.content_kind = wire::WindowContentKind::LayerShellTop;
    assert_eq!(status_texture(&app), None);
}

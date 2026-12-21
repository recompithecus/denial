use super::*;
use denial_core::topology::{
    LogicalPoint, OutputSpec, OutputTransform, PixelSize, TopologyManager,
};

fn bridge() -> WireBridge {
    let topology = TopologyManager::new([OutputSpec {
        id: OutputId(3),
        name: "DSI-1".into(),
        position: LogicalPoint::new(0, 0),
        mode: PixelSize::new(1216, 2688),
        scale_120: 360,
        refresh_millihz: 120_000,
        transform: OutputTransform::Normal,
    }])
    .unwrap();
    let snapshot = topology.snapshot();
    let atlas = AtlasPlan::for_snapshot(&snapshot).unwrap();
    WireBridge::new(&snapshot, &atlas, WorkAreaOptions::default()).unwrap()
}

fn region() -> SavedScreenshot {
    SavedScreenshot {
        path: "/home/simon/Pictures/Screenshots/Screenshot-1765900000-120.png".into(),
        rect: (12.5, 40.0, 200.25, 120.0),
        scale: 3.0,
        pixel_width: 601,
        pixel_height: 360,
        clipboard_item_id: Some(0x1_0000_0007),
        monitor_id: Some(3),
        region: true,
    }
}

#[test]
fn saved_screenshot_reaches_the_shell_with_its_file_and_clipboard_item() {
    let mut bridge = bridge();
    let bytes = bridge.encode_screenshot_saved(&region()).unwrap().to_vec();

    let envelope = fb::root_as_envelope(&bytes).unwrap();
    assert_eq!(envelope.request_id(), 0);
    assert_ne!(envelope.sequence(), 0);
    let action = envelope.payload_as_shell_action().unwrap();
    assert_eq!(action.action(), fb::ShellActionKind::ScreenshotSaved);
    assert!(action.has_monitor_id());
    assert_eq!(action.monitor_id(), 3);
    let screenshot = action.screenshot().unwrap();
    assert_eq!(
        screenshot.path(),
        Some("/home/simon/Pictures/Screenshots/Screenshot-1765900000-120.png")
    );
    let rect = screenshot.rect().unwrap();
    assert_eq!(
        (rect.x(), rect.y(), rect.width(), rect.height()),
        (12.5, 40.0, 200.25, 120.0)
    );
    assert_eq!(screenshot.scale(), 3.0);
    assert_eq!(
        (screenshot.pixel_width(), screenshot.pixel_height()),
        (601, 360)
    );
    assert_eq!(screenshot.clipboard_item_id(), 0x1_0000_0007);
    assert!(screenshot.region());
}

#[test]
fn whole_screen_capture_has_no_monitor_and_may_miss_the_clipboard() {
    let mut bridge = bridge();
    let saved = SavedScreenshot {
        rect: (0.0, 0.0, 405.0, 896.0),
        pixel_width: 1215,
        pixel_height: 2688,
        clipboard_item_id: None,
        monitor_id: None,
        region: false,
        ..region()
    };
    let bytes = bridge.encode_screenshot_saved(&saved).unwrap().to_vec();

    let action = fb::root_as_envelope(&bytes)
        .unwrap()
        .payload_as_shell_action()
        .unwrap();
    assert!(!action.has_monitor_id());
    assert_eq!(action.monitor_id(), -1);
    let screenshot = action.screenshot().unwrap();
    assert_eq!(screenshot.clipboard_item_id(), 0);
    assert!(!screenshot.region());
}

#[test]
fn saved_screenshot_rejects_what_the_shell_could_not_open_or_place() {
    let mut bridge = bridge();
    let rejected = [
        SavedScreenshot {
            path: "Pictures/relative.png".into(),
            ..region()
        },
        SavedScreenshot {
            path: String::new(),
            ..region()
        },
        SavedScreenshot {
            rect: (0.0, 0.0, 0.0, 10.0),
            ..region()
        },
        SavedScreenshot {
            rect: (f64::NAN, 0.0, 10.0, 10.0),
            ..region()
        },
        SavedScreenshot {
            scale: 0.0,
            ..region()
        },
        SavedScreenshot {
            pixel_height: 0,
            ..region()
        },
        SavedScreenshot {
            clipboard_item_id: Some(0),
            ..region()
        },
        SavedScreenshot {
            monitor_id: Some(-2),
            ..region()
        },
    ];
    for saved in rejected {
        assert!(
            bridge.encode_screenshot_saved(&saved).is_err(),
            "accepted {saved:?}"
        );
    }
}

#[test]
fn pending_screenshot_names_the_request_the_shell_answers() {
    let mut bridge = bridge();
    let bytes = bridge.encode_screenshot_pending(41).unwrap().to_vec();

    let envelope = fb::root_as_envelope(&bytes).unwrap();
    assert_eq!(envelope.request_id(), 41);
    let action = envelope.payload_as_shell_action().unwrap();
    assert_eq!(action.action(), fb::ShellActionKind::ScreenshotPending);
    assert!(action.screenshot().is_none());
    assert!(bridge.encode_screenshot_pending(0).is_err());
}

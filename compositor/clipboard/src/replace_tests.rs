use super::*;

/// A PNG header the validator accepts: `width`×1, one IHDR and an IEND.
fn png(width: u32) -> Vec<u8> {
    let mut png = Vec::from(b"\x89PNG\r\n\x1a\n".as_slice());
    png.extend_from_slice(&13u32.to_be_bytes());
    png.extend_from_slice(b"IHDR");
    png.extend_from_slice(&width.to_be_bytes());
    png.extend_from_slice(&1u32.to_be_bytes());
    png.extend_from_slice(&[8, 6, 0, 0, 0]);
    png.extend_from_slice(&0u32.to_be_bytes());
    png.extend_from_slice(&0u32.to_be_bytes());
    png.extend_from_slice(b"IEND");
    png.extend_from_slice(&0u32.to_be_bytes());
    png
}

fn replace_request(item_id: u64, path: &str) -> Vec<u8> {
    let mut encoder = Encoder::new();
    encoder.bytes(REQUEST_MAGIC);
    encoder.u16(PROTOCOL_VERSION);
    encoder.u8(COMMAND_REPLACE_IMAGE);
    encoder.u8(0);
    encoder.u64(item_id);
    encoder.string_u16(path);
    encoder.finish()
}

fn history_ids(manager: &ClipboardManager) -> Vec<u64> {
    manager.lock().history.iter().map(|item| item.id).collect()
}

#[test]
fn replacing_the_selected_screenshot_drops_the_old_pixels_everywhere() {
    let manager = ClipboardManager::default();
    let older = manager.set_text("older").unwrap();
    let shot = manager.set_image_png(png(2)).unwrap();
    manager.take_actions();

    let new_id = manager.replace_image_png(shot, png(3)).unwrap();

    assert_ne!(new_id, shot);
    // In the old one's place, the older entry untouched.
    assert_eq!(history_ids(&manager), vec![new_id, older]);
    assert!(manager.retained_data(shot, "image/png").is_none());
    assert_eq!(
        manager.retained_data(new_id, "image/png").as_deref(),
        Some(png(3).as_slice())
    );
    // A paste now gives the new image.
    assert_eq!(manager.lock().active_history_id(), Some(new_id));
    assert!(matches!(
        manager.take_actions().as_slice(),
        [ClipboardAction::Publish { item_id, paste: false, .. }] if *item_id == new_id
    ));
}

#[test]
fn replacing_an_older_entry_keeps_the_selection_and_the_pin() {
    let manager = ClipboardManager::default();
    let shot = manager.set_image_png(png(2)).unwrap();
    let state = manager.handle_control_packet(&{
        let mut encoder = Encoder::new();
        encoder.bytes(REQUEST_MAGIC);
        encoder.u16(PROTOCOL_VERSION);
        encoder.u8(COMMAND_SET_PINNED);
        encoder.u8(0);
        encoder.u64(shot);
        encoder.u8(1);
        encoder.finish()
    });
    assert_eq!(state[6], RESPONSE_ACK);
    let text = manager.set_text("copied after").unwrap();
    manager.take_actions();

    let new_id = manager.replace_image_png(shot, png(3)).unwrap();

    assert_eq!(history_ids(&manager), vec![text, new_id]);
    assert!(manager.lock().history_item(new_id).unwrap().pinned);
    assert_eq!(manager.lock().active_history_id(), Some(text));
    assert!(manager.take_actions().is_empty());
}

#[test]
fn replacing_while_paused_swaps_denials_own_selection() {
    let manager = ClipboardManager::default();
    let mut encoder = Encoder::new();
    encoder.bytes(REQUEST_MAGIC);
    encoder.u16(PROTOCOL_VERSION);
    encoder.u8(COMMAND_SET_PAUSED);
    encoder.u8(0);
    encoder.u8(1);
    manager.handle_control_packet(&encoder.finish());
    let shot = manager.set_image_png(png(2)).unwrap();
    assert!(history_ids(&manager).is_empty());

    let new_id = manager.replace_image_png(shot, png(3)).unwrap();

    assert!(history_ids(&manager).is_empty());
    assert_eq!(
        manager.retained_data(new_id, "image/png").as_deref(),
        Some(png(3).as_slice())
    );
    assert!(manager.retained_data(shot, "image/png").is_none());
}

#[test]
fn replace_refuses_what_it_cannot_honour() {
    let manager = ClipboardManager::default();
    let shot = manager.set_image_png(png(2)).unwrap();
    assert_eq!(
        manager.replace_image_png(shot + 100, png(3)),
        Err(ClipboardError::NotFound)
    );
    assert_eq!(
        manager.replace_image_png(shot, b"not a png".to_vec()),
        Err(ClipboardError::Unsupported)
    );
    assert_eq!(
        manager.replace_image_file(shot, "relative.png"),
        Err(ClipboardError::BadRequest)
    );
    manager.set_locked(true);
    assert_eq!(
        manager.replace_image_png(shot, png(3)),
        Err(ClipboardError::Locked)
    );
    manager.set_locked(false);
    // Nothing changed on the way.
    assert_eq!(history_ids(&manager), vec![shot]);
}

#[test]
fn the_control_request_reads_the_file_and_answers_with_the_new_id() {
    let manager = ClipboardManager::default();
    let shot = manager.set_image_png(png(2)).unwrap();
    let directory = std::env::temp_dir().join(format!("denial-clipboard-{}", std::process::id()));
    std::fs::create_dir_all(&directory).unwrap();
    let path = directory.join("hidden.png");
    std::fs::write(&path, png(3)).unwrap();

    let response = manager.handle_control_packet(&replace_request(shot, path.to_str().unwrap()));

    assert_eq!(&response[..4], RESPONSE_MAGIC);
    assert_eq!((response[6], response[7]), (RESPONSE_REPLACED, STATUS_OK));
    assert_eq!(response.len(), 8 + 16);
    let revision = u64::from_le_bytes(response[8..16].try_into().unwrap());
    let new_id = u64::from_le_bytes(response[16..24].try_into().unwrap());
    assert_eq!(revision, manager.revision());
    assert_eq!(history_ids(&manager), vec![new_id]);

    let missing = manager.handle_control_packet(&replace_request(
        new_id,
        directory.join("gone.png").to_str().unwrap(),
    ));
    assert_eq!((missing[6], missing[7]), (RESPONSE_ERROR, STATUS_NOT_FOUND));
    std::fs::remove_dir_all(directory).unwrap();
}

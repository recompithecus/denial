//! Replacing one history item with a new PNG, the old one dropped.
//!
//! The screenshot card's Hide writes a redacted copy over a fresh capture;
//! the unredacted image must then leave the clipboard and its history, not
//! stay one paste away. The editor's Done with a redaction needs the same.

use std::io::Read;
use std::path::Path;

use super::*;

/// The longest file path a replace request may carry.
pub const MAX_PATH_BYTES: usize = 2048;

impl ClipboardManager {
    /// Replaces history item `item_id` with the PNG `data` and returns the
    /// new item's id.
    ///
    /// The new item takes the old one's place in the history and its pin;
    /// the old one is gone from the history and from memory. When the old
    /// item is what a paste gives now (Denial's own selection, or an app's
    /// selection the history holds), Denial takes the selection with the new
    /// item, so the old pixels are served to nobody. The item may also be
    /// Denial's selection while the history is paused.
    pub fn replace_image_png(&self, item_id: u64, data: Vec<u8>) -> Result<u64, ClipboardError> {
        if data.len() > MAX_IMAGE_BYTES {
            return Err(ClipboardError::TooLarge);
        }
        let representation =
            validate_representation("image/png", data).ok_or(ClipboardError::Unsupported)?;
        let mut state = self.lock();
        if state.locked {
            return Err(ClipboardError::Locked);
        }
        let old = Arc::clone(
            state
                .retained_item(item_id)
                .ok_or(ClipboardError::NotFound)?,
        );
        let new_id = state.new_item_id();
        let item = Arc::new(item_from_representations(
            new_id,
            ClipboardOrigin::Flutter,
            old.source.clone(),
            vec![representation],
            old.pinned,
        ));
        if let Some(index) = state.history.iter().position(|entry| entry.id == item_id) {
            state.history[index] = Arc::clone(&item);
            state.recalculate_history_bytes();
            state.enforce_limits();
        }
        let selected = match state.current {
            CurrentSelection::Managed { item_id: id, .. } => id == item_id,
            CurrentSelection::External {
                history_item_id, ..
            } => history_item_id == Some(item_id),
            CurrentSelection::None => false,
        };
        if selected {
            let epoch = state.new_epoch();
            state.current = CurrentSelection::Managed {
                epoch,
                item_id: new_id,
            };
            state.managed = Some(item);
            state.pending_capture = None;
            state.actions.clear();
            state.actions.push_back(ClipboardAction::Publish {
                epoch,
                item_id: new_id,
                paste: false,
            });
        } else if state.managed.as_ref().is_some_and(|m| m.id == item_id) {
            state.managed = None;
        }
        state.bump_revision();
        Ok(new_id)
    }

    /// [`Self::replace_image_png`] with the PNG read from the absolute
    /// `path`: a regular file of at most [`MAX_IMAGE_BYTES`].
    pub fn replace_image_file(&self, item_id: u64, path: &str) -> Result<u64, ClipboardError> {
        self.replace_image_png(item_id, read_png_file(path)?)
    }
}

fn read_png_file(path: &str) -> Result<Vec<u8>, ClipboardError> {
    let path = Path::new(path);
    if !path.is_absolute() {
        return Err(ClipboardError::BadRequest);
    }
    let file = std::fs::File::open(path).map_err(|_| ClipboardError::NotFound)?;
    let metadata = file.metadata().map_err(|_| ClipboardError::NotFound)?;
    if !metadata.is_file() {
        return Err(ClipboardError::Unsupported);
    }
    if metadata.len() > MAX_IMAGE_BYTES as u64 {
        return Err(ClipboardError::TooLarge);
    }
    let mut data = Vec::with_capacity(metadata.len() as usize);
    // The file may grow after the size check: never read past the limit.
    file.take(MAX_IMAGE_BYTES as u64 + 1)
        .read_to_end(&mut data)
        .map_err(|_| ClipboardError::NotFound)?;
    if data.len() > MAX_IMAGE_BYTES {
        return Err(ClipboardError::TooLarge);
    }
    Ok(data)
}

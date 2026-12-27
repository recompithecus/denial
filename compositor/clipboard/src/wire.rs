//! The binary control API: request decoding and response encoding.

use super::*;

pub(crate) const REQUEST_MAGIC: &[u8; 4] = b"DCLP";
pub(crate) const RESPONSE_MAGIC: &[u8; 4] = b"DCLS";
pub(crate) const PROTOCOL_VERSION: u16 = 1;

pub(crate) const COMMAND_SNAPSHOT: u8 = 0;
pub(crate) const COMMAND_READ: u8 = 1;
pub(crate) const COMMAND_ACTIVATE: u8 = 2;
pub(crate) const COMMAND_SET_PINNED: u8 = 3;
pub(crate) const COMMAND_DELETE: u8 = 4;
pub(crate) const COMMAND_CLEAR: u8 = 5;
pub(crate) const COMMAND_SET_PAUSED: u8 = 6;
pub(crate) const COMMAND_START_DRAG: u8 = 7;
pub(crate) const COMMAND_REPLACE_IMAGE: u8 = 8;

pub(crate) const RESPONSE_ACK: u8 = 0;
pub(crate) const RESPONSE_SNAPSHOT: u8 = 1;
pub(crate) const RESPONSE_DATA: u8 = 2;
pub(crate) const RESPONSE_REPLACED: u8 = 3;
pub(crate) const RESPONSE_ERROR: u8 = u8::MAX;

pub(crate) const STATUS_OK: u8 = 0;
pub(crate) const STATUS_BAD_REQUEST: u8 = 1;
pub(crate) const STATUS_NOT_FOUND: u8 = 2;
pub(crate) const STATUS_LOCKED: u8 = 3;
pub(crate) const STATUS_TOO_LARGE: u8 = 4;
pub(crate) const STATUS_UNSUPPORTED: u8 = 5;

pub(crate) const SNAPSHOT_PAUSED: u8 = 1 << 0;
pub(crate) const SNAPSHOT_LOCKED: u8 = 1 << 1;
pub(crate) const ENTRY_PINNED: u8 = 1 << 0;
pub(crate) const ENTRY_ACTIVE: u8 = 1 << 1;

pub(crate) enum ClipboardRequest {
    Snapshot { query: String },
    Read { item_id: u64, mime_type: String },
    Activate { item_id: u64 },
    SetPinned { item_id: u64, pinned: bool },
    Delete { item_id: u64 },
    Clear,
    SetPaused { paused: bool },
    StartDrag { item_id: u64 },
    ReplaceImage { item_id: u64, path: String },
}

pub(crate) fn decode_request(packet: &[u8]) -> Result<ClipboardRequest, ClipboardError> {
    if packet.len() > MAX_REQUEST_BYTES {
        return Err(ClipboardError::TooLarge);
    }
    let mut decoder = Decoder::new(packet);
    if decoder.take(4)? != REQUEST_MAGIC
        || decoder.u16()? != PROTOCOL_VERSION
        || decoder.u8()? > COMMAND_REPLACE_IMAGE
    {
        return Err(ClipboardError::BadRequest);
    }
    let command = packet[6];
    if decoder.u8()? != 0 {
        return Err(ClipboardError::BadRequest);
    }
    let request = match command {
        COMMAND_SNAPSHOT => {
            let query = decoder.string_u16(MAX_QUERY_BYTES)?;
            ClipboardRequest::Snapshot { query }
        }
        COMMAND_READ => ClipboardRequest::Read {
            item_id: decoder.nonzero_u64()?,
            mime_type: decoder.string_u16(MAX_MIME_BYTES)?,
        },
        COMMAND_ACTIVATE => ClipboardRequest::Activate {
            item_id: decoder.nonzero_u64()?,
        },
        COMMAND_SET_PINNED => ClipboardRequest::SetPinned {
            item_id: decoder.nonzero_u64()?,
            pinned: decoder.boolean()?,
        },
        COMMAND_DELETE => ClipboardRequest::Delete {
            item_id: decoder.nonzero_u64()?,
        },
        COMMAND_CLEAR => ClipboardRequest::Clear,
        COMMAND_SET_PAUSED => ClipboardRequest::SetPaused {
            paused: decoder.boolean()?,
        },
        COMMAND_START_DRAG => ClipboardRequest::StartDrag {
            item_id: decoder.nonzero_u64()?,
        },
        COMMAND_REPLACE_IMAGE => ClipboardRequest::ReplaceImage {
            item_id: decoder.nonzero_u64()?,
            path: decoder.string_u16(super::replace::MAX_PATH_BYTES)?,
        },
        _ => return Err(ClipboardError::BadRequest),
    };
    if !decoder.is_empty() {
        return Err(ClipboardError::BadRequest);
    }
    Ok(request)
}

pub(crate) fn encode_header(kind: u8, status: u8) -> Encoder {
    let mut encoder = Encoder::new();
    encoder.bytes(RESPONSE_MAGIC);
    encoder.u16(PROTOCOL_VERSION);
    encoder.u8(kind);
    encoder.u8(status);
    encoder
}

pub(crate) fn encode_ack(revision: u64) -> Vec<u8> {
    let mut encoder = encode_header(RESPONSE_ACK, STATUS_OK);
    encoder.u64(revision);
    encoder.finish()
}

/// A replaced item: the revision, then the new item's id.
pub(crate) fn encode_replaced(revision: u64, item_id: u64) -> Vec<u8> {
    let mut encoder = encode_header(RESPONSE_REPLACED, STATUS_OK);
    encoder.u64(revision);
    encoder.u64(item_id);
    encoder.finish()
}

pub(crate) fn encode_error(error: ClipboardError) -> Vec<u8> {
    let mut encoder = encode_header(RESPONSE_ERROR, error.status());
    encoder.string_u16(error.message());
    encoder.finish()
}

pub(crate) fn encode_data(item_id: u64, mime_type: &str, data: &[u8]) -> Vec<u8> {
    let mut encoder = encode_header(RESPONSE_DATA, STATUS_OK);
    encoder.u64(item_id);
    encoder.string_u16(mime_type);
    encoder.u64(data.len().try_into().unwrap_or(u64::MAX));
    encoder.bytes(data);
    encoder.finish()
}

pub(crate) fn encode_snapshot(state: &ClipboardState, folded_query: &str) -> Vec<u8> {
    let mut encoder = encode_header(RESPONSE_SNAPSHOT, STATUS_OK);
    encoder.u64(state.revision);
    let history_bytes = if state.locked { 0 } else { state.history_bytes };
    encoder.u64(history_bytes.try_into().unwrap_or(u64::MAX));
    let active_id = (!state.locked)
        .then(|| state.active_history_id())
        .flatten()
        .unwrap_or(0);
    encoder.u64(active_id);
    let flags =
        (u8::from(state.paused) * SNAPSHOT_PAUSED) | (u8::from(state.locked) * SNAPSHOT_LOCKED);
    encoder.u8(flags);

    let visible = if state.locked {
        Vec::new()
    } else {
        state
            .history
            .iter()
            .filter(|item| item.matches(folded_query))
            .take(MAX_HISTORY_ITEMS)
            .collect::<Vec<_>>()
    };
    encoder.u16(visible.len().try_into().unwrap_or(u16::MAX));
    for item in visible {
        encoder.u64(item.id);
        encoder.u64(item.captured_unix_ms);
        encoder.u64(item.byte_len.try_into().unwrap_or(u64::MAX));
        encoder.u32(item.width);
        encoder.u32(item.height);
        encoder.u8(item.origin as u8);
        encoder.u8(item.kind as u8);
        let flags = (u8::from(item.pinned) * ENTRY_PINNED)
            | (u8::from(active_id == item.id) * ENTRY_ACTIVE);
        encoder.u8(flags);
        encoder.u8(item.representations.len().try_into().unwrap_or(u8::MAX));
        encoder.string_u16(&item.preview);
        encoder.string_u16(
            item.source
                .as_ref()
                .map(|source| source.app_id.as_str())
                .unwrap_or_default(),
        );
        encoder.string_u16(
            item.source
                .as_ref()
                .map(|source| source.title.as_str())
                .unwrap_or_default(),
        );
        for representation in &item.representations {
            encoder.string_u16(&representation.mime_type);
        }
    }
    encoder.finish()
}

pub(crate) struct Decoder<'a> {
    bytes: &'a [u8],
    cursor: usize,
}

impl<'a> Decoder<'a> {
    pub(crate) fn new(bytes: &'a [u8]) -> Self {
        Self { bytes, cursor: 0 }
    }

    pub(crate) fn take(&mut self, length: usize) -> Result<&'a [u8], ClipboardError> {
        let end = self
            .cursor
            .checked_add(length)
            .ok_or(ClipboardError::BadRequest)?;
        let value = self
            .bytes
            .get(self.cursor..end)
            .ok_or(ClipboardError::BadRequest)?;
        self.cursor = end;
        Ok(value)
    }

    pub(crate) fn u8(&mut self) -> Result<u8, ClipboardError> {
        Ok(self.take(1)?[0])
    }

    pub(crate) fn u16(&mut self) -> Result<u16, ClipboardError> {
        Ok(u16::from_le_bytes(
            self.take(2)?
                .try_into()
                .map_err(|_| ClipboardError::BadRequest)?,
        ))
    }

    pub(crate) fn u64(&mut self) -> Result<u64, ClipboardError> {
        Ok(u64::from_le_bytes(
            self.take(8)?
                .try_into()
                .map_err(|_| ClipboardError::BadRequest)?,
        ))
    }

    pub(crate) fn nonzero_u64(&mut self) -> Result<u64, ClipboardError> {
        let value = self.u64()?;
        (value != 0)
            .then_some(value)
            .ok_or(ClipboardError::BadRequest)
    }

    pub(crate) fn boolean(&mut self) -> Result<bool, ClipboardError> {
        match self.u8()? {
            0 => Ok(false),
            1 => Ok(true),
            _ => Err(ClipboardError::BadRequest),
        }
    }

    pub(crate) fn string_u16(&mut self, maximum: usize) -> Result<String, ClipboardError> {
        let length = usize::from(self.u16()?);
        if length > maximum {
            return Err(ClipboardError::TooLarge);
        }
        let value =
            std::str::from_utf8(self.take(length)?).map_err(|_| ClipboardError::BadRequest)?;
        if value.as_bytes().contains(&0) {
            return Err(ClipboardError::BadRequest);
        }
        Ok(value.to_owned())
    }

    pub(crate) fn is_empty(&self) -> bool {
        self.cursor == self.bytes.len()
    }
}

pub(crate) struct Encoder {
    bytes: Vec<u8>,
}

impl Encoder {
    pub(crate) fn new() -> Self {
        Self {
            bytes: Vec::with_capacity(256),
        }
    }

    pub(crate) fn bytes(&mut self, value: &[u8]) {
        self.bytes.extend_from_slice(value);
    }

    pub(crate) fn u8(&mut self, value: u8) {
        self.bytes.push(value);
    }

    pub(crate) fn u16(&mut self, value: u16) {
        self.bytes.extend_from_slice(&value.to_le_bytes());
    }

    pub(crate) fn u32(&mut self, value: u32) {
        self.bytes.extend_from_slice(&value.to_le_bytes());
    }

    pub(crate) fn u64(&mut self, value: u64) {
        self.bytes.extend_from_slice(&value.to_le_bytes());
    }

    pub(crate) fn string_u16(&mut self, value: &str) {
        let length = u16::try_from(value.len()).unwrap_or(u16::MAX);
        self.u16(length);
        self.bytes(&value.as_bytes()[..usize::from(length)]);
    }

    pub(crate) fn finish(self) -> Vec<u8> {
        self.bytes
    }
}

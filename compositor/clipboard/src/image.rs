//! Image headers: the size a PNG, JPEG or WebP says it has, read without
//! decoding it.

use super::{MAX_IMAGE_DIMENSION, MAX_IMAGE_PIXELS};

pub(crate) fn validate_image(mime_type: &str, data: &[u8]) -> Option<(u32, u32)> {
    let mime_type = mime_type.to_ascii_lowercase();
    let dimensions = match mime_type.as_str() {
        "image/png" => png_dimensions(data),
        "image/jpeg" | "image/jpg" => jpeg_dimensions(data),
        "image/webp" => webp_dimensions(data),
        _ => None,
    }?;
    valid_image_dimensions(dimensions).then_some(dimensions)
}

pub(crate) fn valid_image_dimensions((width, height): (u32, u32)) -> bool {
    width > 0
        && height > 0
        && width <= MAX_IMAGE_DIMENSION
        && height <= MAX_IMAGE_DIMENSION
        && u64::from(width) * u64::from(height) <= MAX_IMAGE_PIXELS
}

pub(crate) fn png_dimensions(data: &[u8]) -> Option<(u32, u32)> {
    const SIGNATURE: &[u8; 8] = b"\x89PNG\r\n\x1a\n";
    if !data.starts_with(SIGNATURE) {
        return None;
    }
    let mut cursor = SIGNATURE.len();
    let mut dimensions = None;
    let mut saw_iend = false;
    while cursor.checked_add(12)? <= data.len() {
        let length = u32::from_be_bytes(data.get(cursor..cursor + 4)?.try_into().ok()?) as usize;
        let kind = data.get(cursor + 4..cursor + 8)?;
        let payload_start = cursor + 8;
        let payload_end = payload_start.checked_add(length)?;
        let chunk_end = payload_end.checked_add(4)?;
        if chunk_end > data.len() {
            return None;
        }
        if dimensions.is_none() {
            if kind != b"IHDR" || length != 13 {
                return None;
            }
            dimensions = Some((
                u32::from_be_bytes(
                    data.get(payload_start..payload_start + 4)?
                        .try_into()
                        .ok()?,
                ),
                u32::from_be_bytes(
                    data.get(payload_start + 4..payload_start + 8)?
                        .try_into()
                        .ok()?,
                ),
            ));
        }
        cursor = chunk_end;
        if kind == b"IEND" {
            if length != 0 || cursor != data.len() {
                return None;
            }
            saw_iend = true;
            break;
        }
    }
    saw_iend.then_some(dimensions?)
}

pub(crate) fn jpeg_dimensions(data: &[u8]) -> Option<(u32, u32)> {
    data.strip_prefix(&[0xff, 0xd8])?
        .strip_suffix(&[0xff, 0xd9])?;
    let mut cursor = 2usize;
    while cursor + 1 < data.len() {
        while data.get(cursor) == Some(&0xff) {
            cursor += 1;
        }
        let marker = *data.get(cursor)?;
        cursor += 1;
        if marker == 0xd9 || marker == 0xda {
            break;
        }
        if marker == 0x01 || (0xd0..=0xd7).contains(&marker) {
            continue;
        }
        let segment_len =
            u16::from_be_bytes(data.get(cursor..cursor + 2)?.try_into().ok()?) as usize;
        if segment_len < 2 {
            return None;
        }
        let segment_end = cursor.checked_add(segment_len)?;
        if segment_end > data.len() {
            return None;
        }
        if matches!(
            marker,
            0xc0 | 0xc1
                | 0xc2
                | 0xc3
                | 0xc5
                | 0xc6
                | 0xc7
                | 0xc9
                | 0xca
                | 0xcb
                | 0xcd
                | 0xce
                | 0xcf
        ) {
            if segment_len < 7 {
                return None;
            }
            let height =
                u16::from_be_bytes(data.get(cursor + 3..cursor + 5)?.try_into().ok()?) as u32;
            let width =
                u16::from_be_bytes(data.get(cursor + 5..cursor + 7)?.try_into().ok()?) as u32;
            return Some((width, height));
        }
        cursor = segment_end;
    }
    None
}

pub(crate) fn webp_dimensions(data: &[u8]) -> Option<(u32, u32)> {
    if data.len() < 20 || &data[..4] != b"RIFF" || &data[8..12] != b"WEBP" {
        return None;
    }
    let riff_size = u32::from_le_bytes(data.get(4..8)?.try_into().ok()?) as usize;
    if riff_size.checked_add(8)? != data.len() {
        return None;
    }
    let mut cursor = 12usize;
    while cursor.checked_add(8)? <= data.len() {
        let kind = data.get(cursor..cursor + 4)?;
        let length =
            u32::from_le_bytes(data.get(cursor + 4..cursor + 8)?.try_into().ok()?) as usize;
        let payload_start = cursor + 8;
        let payload_end = payload_start.checked_add(length)?;
        if payload_end > data.len() {
            return None;
        }
        let payload = &data[payload_start..payload_end];
        let dimensions = match kind {
            b"VP8X" if payload.len() >= 10 => Some((
                1 + read_u24_le(&payload[4..7]),
                1 + read_u24_le(&payload[7..10]),
            )),
            b"VP8L" if payload.len() >= 5 && payload[0] == 0x2f => {
                let bits = u32::from_le_bytes(payload[1..5].try_into().ok()?);
                Some((1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff)))
            }
            b"VP8 " if payload.len() >= 10 && payload[3..6] == [0x9d, 0x01, 0x2a] => Some((
                u16::from_le_bytes(payload[6..8].try_into().ok()?) as u32 & 0x3fff,
                u16::from_le_bytes(payload[8..10].try_into().ok()?) as u32 & 0x3fff,
            )),
            _ => None,
        };
        if dimensions.is_some() {
            return dimensions;
        }
        cursor = payload_end.checked_add(length & 1)?;
    }
    None
}

pub(crate) fn read_u24_le(bytes: &[u8]) -> u32 {
    u32::from(bytes[0]) | (u32::from(bytes[1]) << 8) | (u32::from(bytes[2]) << 16)
}

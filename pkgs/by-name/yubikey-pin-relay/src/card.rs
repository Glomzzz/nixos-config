//! Card-prompt matching, PIN validation and USB device identity (pinentry.py CARD_PROMPT,
//! valid_pin, device_generation).

use std::fs;
use std::path::Path;

const HEAD: &[u8] = b"Please unlock the card\n\n";

/// The USB device that the saved PIN is bound to: sysfs name, bus and device number.
pub struct Device {
    pub name: String,
    pub bus: i64,
    pub devnum: i64,
}

/// Matches the description the way pinentry.py's CARD_PROMPT regex does. Returns the serial with
/// its spaces removed and the optional signature counter. The match is anchored at the start of
/// the text or after a blank line, and at the end of the text.
pub fn parse_card_prompt(desc: &[u8]) -> Option<(String, Option<u128>)> {
    let mut start = 0;
    while let Some(offset) = find(&desc[start..], HEAD) {
        let at = start + offset;
        let anchored = at == 0 || (at >= 2 && &desc[at - 2..at] == b"\n\n");
        if anchored {
            if let Some(found) = parse_tail(&desc[at + HEAD.len()..]) {
                return Some(found);
            }
        }
        start = at + 1;
    }
    None
}

fn find(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    haystack
        .windows(needle.len())
        .position(|window| window == needle)
}

fn eat(text: &[u8], at: usize, literal: &[u8]) -> Option<usize> {
    text.get(at..)?
        .starts_with(literal)
        .then_some(at + literal.len())
}

fn parse_tail(text: &[u8]) -> Option<(String, Option<u128>)> {
    let mut i = 0;
    if text.first() == Some(&0x1e) {
        i += 1;
    }
    i = eat(text, i, b"Number")?;
    if text.get(i) == Some(&0x1f) {
        i += 1;
    }
    i = eat(text, i, b": ")?;
    let digits_start = i;
    while i < text.len() && (text[i].is_ascii_digit() || text[i] == b' ') {
        i += 1;
    }
    if i == digits_start {
        return None;
    }
    let serial: String = text[digits_start..i]
        .iter()
        .filter(|&&b| b != b' ')
        .map(|&b| b as char)
        .collect();
    i = eat(text, i, b"\nHolder")?;
    if text.get(i) == Some(&0x1f) {
        i += 1;
    }
    i = eat(text, i, b": ")?;
    while i < text.len() && text[i] != b'\r' && text[i] != b'\n' {
        i += 1;
    }
    if i == text.len() {
        return Some((serial, None));
    }
    let mut j = eat(text, i, b"\nCounter")?;
    if text.get(j) == Some(&0x1f) {
        j += 1;
    }
    j = eat(text, j, b": ")?;
    let digits = &text[j..];
    if digits.is_empty() || !digits.iter().all(u8::is_ascii_digit) {
        return None;
    }
    let counter = std::str::from_utf8(digits).ok()?.parse::<u128>().ok()?;
    Some((serial, Some(counter)))
}

/// pinentry.py valid_pin: 6 to 127 bytes, no control characters, valid UTF-8.
pub fn valid_pin(pin: &[u8]) -> bool {
    (6..=127).contains(&pin.len())
        && pin.iter().all(|&c| c >= 32 && c != 127)
        && std::str::from_utf8(pin).is_ok()
}

fn read_trimmed(path: &Path) -> Option<String> {
    fs::read_to_string(path)
        .ok()
        .map(|text| text.trim().to_string())
}

fn read_int(path: &Path) -> Option<i64> {
    read_trimmed(path)?.parse().ok()
}

/// pinentry.py device_generation: the single YubiKey (vendor 1050) whose serial matches, or None
/// when there are zero or several candidates.
pub fn device_generation(usb_root: &Path, serial: &str) -> Option<Device> {
    let mut found = Vec::new();
    for entry in fs::read_dir(usb_root).ok()?.flatten() {
        let path = entry.path();
        if read_trimmed(&path.join("idVendor")).as_deref() != Some("1050") {
            continue;
        }
        let Some(bus) = read_int(&path.join("busnum")) else {
            continue;
        };
        let Some(devnum) = read_int(&path.join("devnum")) else {
            continue;
        };
        let usb_serial = path.join("serial");
        if usb_serial.exists() && read_trimmed(&usb_serial).as_deref() != Some(serial) {
            continue;
        }
        found.push(Device {
            name: entry.file_name().to_string_lossy().into_owned(),
            bus,
            devnum,
        });
    }
    if found.len() == 1 {
        found.pop()
    } else {
        None
    }
}

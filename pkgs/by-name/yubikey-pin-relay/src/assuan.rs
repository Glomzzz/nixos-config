//! Assuan line handling shared by the client and the service: bounded line reads, percent codecs.

use std::io::{self, BufRead};

/// Longest accepted line, newline included (pinentry.py reads MAX_LINE + 1 bytes).
pub const MAX_LINE: usize = 4096;

/// `Io` is what pinentry.py catches in main() and answers with ERR; `Uncaught` is a Python
/// exception that main() does not catch (traceback, exit 1, no ERR line).
#[derive(Debug)]
pub enum Fail {
    Io(io::Error),
    Uncaught,
}

impl From<io::Error> for Fail {
    fn from(error: io::Error) -> Self {
        Fail::Io(error)
    }
}

pub fn invalid(message: &str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}

/// Reads one line like pinentry.py read_line: at most MAX_LINE bytes; an over-long line or a
/// partial line at EOF is an error. An empty result means EOF.
pub fn read_line<R: BufRead>(reader: &mut R) -> Result<Vec<u8>, Fail> {
    let mut line: Vec<u8> = Vec::new();
    loop {
        if line.len() > MAX_LINE {
            return Err(Fail::Io(invalid("Invalid Assuan line")));
        }
        let buffer = reader.fill_buf()?;
        if buffer.is_empty() {
            break;
        }
        let take = (MAX_LINE + 1 - line.len()).min(buffer.len());
        let chunk = &buffer[..take];
        if let Some(position) = chunk.iter().position(|&b| b == b'\n') {
            line.extend_from_slice(&chunk[..=position]);
            reader.consume(position + 1);
            break;
        }
        line.extend_from_slice(chunk);
        reader.consume(take);
    }
    if line.len() > MAX_LINE || line.last().is_some_and(|&b| b != b'\n') {
        return Err(Fail::Io(invalid("Invalid Assuan line")));
    }
    Ok(line)
}

/// `line.split(maxsplit=1)[0].upper()` in Python: the first word, uppercased; None when blank.
pub fn first_word(line: &[u8]) -> Option<Vec<u8>> {
    let is_space = |b: &u8| matches!(*b, b' ' | b'\t' | b'\n' | b'\r' | 0x0b | 0x0c);
    let start = line.iter().position(|b| !is_space(b))?;
    let end = line[start..]
        .iter()
        .position(is_space)
        .map_or(line.len(), |offset| start + offset);
    Some(line[start..end].to_ascii_uppercase())
}

/// `line.rstrip(b"\r\n")`.
pub fn strip_eol(line: &[u8]) -> &[u8] {
    let mut end = line.len();
    while end > 0 && matches!(line[end - 1], b'\r' | b'\n') {
        end -= 1;
    }
    &line[..end]
}

/// `line.partition(b" ")`.
pub fn partition(line: &[u8]) -> (&[u8], &[u8]) {
    match line.iter().position(|&b| b == b' ') {
        Some(position) => (&line[..position], &line[position + 1..]),
        None => (line, &[]),
    }
}

/// `urllib.parse.unquote_to_bytes`: decodes %XX and leaves malformed escapes alone.
pub fn unquote(data: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(data.len());
    let mut i = 0;
    while i < data.len() {
        if data[i] == b'%' && i + 2 < data.len() {
            if let (Some(high), Some(low)) = (hex(data[i + 1]), hex(data[i + 2])) {
                out.push(high << 4 | low);
                i += 3;
                continue;
            }
        }
        out.push(data[i]);
        i += 1;
    }
    out
}

fn hex(byte: u8) -> Option<u8> {
    (byte as char).to_digit(16).map(|digit| digit as u8)
}

/// Percent-encodes everything except unreserved characters, so a value fits in one protocol token.
pub fn quote(data: &[u8]) -> String {
    let mut out = String::with_capacity(data.len());
    for &byte in data {
        if byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'.' | b'_' | b'~') {
            out.push(byte as char);
        } else {
            out.push_str(&format!("%{byte:02X}"));
        }
    }
    out
}

/// The D-line escaping pinentry.py applies to a PIN: %, CR and LF only.
pub fn escape_data(data: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(data.len());
    for &byte in data {
        match byte {
            b'%' => out.extend_from_slice(b"%25"),
            b'\r' => out.extend_from_slice(b"%0D"),
            b'\n' => out.extend_from_slice(b"%0A"),
            _ => out.push(byte),
        }
    }
    out
}

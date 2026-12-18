//! Chinese-aware Emacs word motion. No other edit uses this dictionary.
use std::io::{BufRead, BufReader};
use std::sync::LazyLock;

use jieba_rs::Jieba;
use regex::Regex;

use super::graphemes::{
    ensure_grapheme_boundary_next, ensure_grapheme_boundary_prev, prev_grapheme_boundary,
};
use crate::Direction;

const MAX_RUN_BYTES: usize = 4096;
static HAN: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\p{Unified_Ideograph}+").unwrap());
static JIEBA: LazyLock<Option<Jieba>> = LazyLock::new(load);

fn load() -> Option<Jieba> {
    let mut jieba = Jieba::empty();
    let main = std::fs::File::open(env!("NU_HAN_MAIN_DICT")).ok()?;
    jieba.load_dict(&mut BufReader::new(main)).ok()?;
    // cppjieba accepts word, word/tag, and word/frequency/tag. Loading a
    // second dictionary via load_dict would reset jieba-rs's frequency sum.
    let user = std::fs::File::open(env!("NU_HAN_USER_DICT")).ok()?;
    for line in BufReader::new(user).lines() {
        let line = line.ok()?;
        let mut fields = line.split_whitespace();
        let Some(word) = fields.next() else { continue };
        match (fields.next(), fields.next(), fields.next()) {
            (None, None, None) => {
                jieba.add_word(word, None, None);
            }
            (Some(tag), None, None) => {
                jieba.add_word(word, None, Some(tag));
            }
            (Some(freq), Some(tag), None) => {
                jieba.add_word(word, Some(freq.parse().ok()?), Some(tag));
            }
            _ => return None,
        }
    }
    Some(jieba)
}

fn boundaries(run: &str) -> Option<Vec<usize>> {
    if !(1..=MAX_RUN_BYTES).contains(&run.len()) {
        return None;
    }
    let jieba = JIEBA.as_ref()?;
    let mut cuts = vec![0];
    let mut end = 0;
    for token in jieba.cut(run, true) {
        if token.byte_start != end
            || token.byte_end <= end
            || run.get(end..token.byte_end)? != token.word
        {
            return None;
        }
        end = token.byte_end;
        cuts.push(end);
    }
    (end == run.len()).then_some(cuts)
}

/// Refine the word the normal motion targets, leaving non-Han behavior alone.
/// Choose the whole run, including text on both sides of the caret, so a word
/// does not get resegmented differently depending on where the move starts.
pub(super) fn target(
    buf: &str,
    origin: usize,
    native: usize,
    direction: Direction,
) -> Option<usize> {
    if origin == native {
        return None;
    }
    let probe = match direction {
        Direction::Forward => prev_grapheme_boundary(buf, native),
        Direction::Backward => native,
    };
    let mut scalar = [0; 4];
    if !HAN.is_match(buf.get(probe..)?.chars().next()?.encode_utf8(&mut scalar)) {
        return None;
    }
    // Examine at most one bounded window in either direction. A run crossing
    // the window's edge is too large; don't cut it into a partial dictionary word.
    let mut lo = probe.saturating_sub(MAX_RUN_BYTES);
    while !buf.is_char_boundary(lo) {
        lo += 1;
    }
    let mut hi = probe.saturating_add(MAX_RUN_BYTES + 4).min(buf.len());
    while !buf.is_char_boundary(hi) {
        hi -= 1;
    }
    let run = HAN
        .find_iter(&buf[lo..hi])
        .find(|r| (r.start() + lo..r.end() + lo).contains(&probe))?;
    let start = lo + run.start();
    let end = lo + run.end();
    if (start == lo && lo != 0) || (end == hi && hi != buf.len()) {
        return None;
    }
    let cuts = boundaries(run.as_str())?;
    match direction {
        Direction::Forward => cuts
            .into_iter()
            .skip(1)
            .filter_map(|cut| {
                let slot = start + cut;
                let ceiling = ensure_grapheme_boundary_next(buf, slot);
                (cut == run.len() || slot == ceiling).then_some(ceiling)
            })
            .find(|cut| *cut > origin),
        Direction::Backward => cuts
            .into_iter()
            .rev()
            .skip(1)
            .map(|cut| ensure_grapheme_boundary_prev(buf, start + cut))
            .find(|cut| *cut < origin),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_shared_fixture_byte_cuts() {
        let cases: serde_json::Value =
            serde_json::from_str(include_str!(env!("NU_HAN_FIXTURE"))).unwrap();
        for case in cases.as_array().unwrap() {
            let buf = case["text"].as_str().unwrap();
            let mut cuts = Vec::new();
            for run in HAN.find_iter(buf) {
                for cut in boundaries(run.as_str()).unwrap() {
                    let at = run.start() + cut;
                    if at > 0 && at < buf.len() && ensure_grapheme_boundary_prev(buf, at) == at {
                        cuts.push(at);
                    }
                }
            }
            let expected: Vec<_> = case["cuts"]
                .as_array()
                .unwrap()
                .iter()
                .map(|cut| cut.as_u64().unwrap() as usize)
                .collect();
            assert_eq!(cuts, expected);
        }
    }
}

use crate::Action;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Cursor {
    pub line: usize,
    pub column: usize,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Selection {
    pub anchor: Cursor,
    pub cursor: Cursor,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Motion {
    pub cursor: Cursor,
    pub selection: Option<Selection>,
}

fn flattened(lines: &[String]) -> Vec<char> {
    let mut text = Vec::new();
    for (index, line) in lines.iter().enumerate() {
        if index > 0 {
            text.push('\n');
        }
        text.extend(line.chars());
    }
    text
}

pub fn paragraph_line(lines: &[String], current: usize, forward: bool) -> usize {
    if lines.is_empty() {
        return 0;
    }
    let current = current.min(lines.len() - 1);
    if forward {
        ((current + 1)..lines.len())
            .find(|index| lines[*index].is_empty())
            .unwrap_or(lines.len() - 1)
    } else {
        (0..current)
            .rev()
            .find(|index| lines[*index].is_empty())
            .unwrap_or(0)
    }
}

pub fn move_motion(
    lines: &[String],
    cursor: Cursor,
    selection: Option<Selection>,
    action: Action,
    selecting: bool,
) -> Motion {
    if lines.is_empty() {
        return Motion {
            cursor: Cursor { line: 0, column: 0 },
            selection: None,
        };
    }
    let line = cursor.line.min(lines.len() - 1);
    let chars: Vec<Vec<char>> = lines.iter().map(|line| line.chars().collect()).collect();
    let col = cursor.column.min(chars[line].len());
    let text = flattened(lines);
    let offset: usize = chars
        .iter()
        .take(line)
        .map(|row| row.len() + 1)
        .sum::<usize>()
        + col;
    let new_offset = match action {
        Action::CharLeft if col > 0 => offset - 1,
        Action::CharLeft if line > 0 => offset - 1,
        Action::CharRight if col < chars[line].len() => offset + 1,
        Action::CharRight if line + 1 < lines.len() => offset + 1,
        Action::WordBackward => {
            let mut i = offset;
            while i > 0 && !word_char(text[i - 1]) {
                i -= 1;
            }
            while i > 0 && word_char(text[i - 1]) {
                i -= 1;
            }
            i
        }
        Action::WordForward => {
            let mut i = offset;
            while i < text.len() && !word_char(text[i]) {
                i += 1;
            }
            while i < text.len() && word_char(text[i]) {
                i += 1;
            }
            i
        }
        Action::ParagraphBackward => (0..line)
            .rev()
            .find(|&y| lines[y].is_empty())
            .map_or(0, |y| chars[..y].iter().map(|row| row.len() + 1).sum()),
        Action::ParagraphForward => (line + 1..lines.len())
            .find(|&y| lines[y].is_empty())
            .map_or(text.len(), |y| {
                chars[..y].iter().map(|row| row.len() + 1).sum()
            }),
        Action::LineStart => offset - col,
        Action::LineEnd => offset - col + chars[line].len(),
        Action::BufferStart => 0,
        Action::BufferEnd => text.len(),
        _ => offset,
    };
    let target = cursor_at(&chars, new_offset);
    let anchor = selection
        .map(|existing| existing.anchor)
        .or_else(|| selecting.then_some(cursor));
    let next_selection = anchor
        .map(|anchor| Selection {
            anchor,
            cursor: target,
        })
        .filter(|selection| selection.anchor != selection.cursor);
    Motion {
        cursor: target,
        selection: next_selection,
    }
}

fn word_char(ch: char) -> bool {
    ch.is_alphanumeric() || ch == '_'
}
fn cursor_at(lines: &[Vec<char>], mut offset: usize) -> Cursor {
    for (line, chars) in lines.iter().enumerate() {
        if offset <= chars.len() {
            return Cursor {
                line,
                column: offset,
            };
        }
        offset = offset.saturating_sub(chars.len() + 1);
    }
    let line = lines.len().saturating_sub(1);
    Cursor {
        line,
        column: lines.get(line).map_or(0, Vec::len),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn lines(values: &[&str]) -> Vec<String> {
        values.iter().map(|v| (*v).to_owned()).collect()
    }
    #[test]
    fn paragraph_stops_include_each_empty_line_and_fallback_to_edges() {
        let text = lines(&["a", "", "", "b"]);
        assert_eq!(paragraph_line(&text, 0, true), 1);
        assert_eq!(paragraph_line(&text, 1, true), 2);
        assert_eq!(paragraph_line(&text, 2, false), 1);
        assert_eq!(paragraph_line(&text, 0, false), 0);
    }
    #[test]
    fn paragraph_whitespace_is_not_a_blank_line() {
        let text = lines(&["a", " ", "b"]);
        assert_eq!(paragraph_line(&text, 0, true), 2);
    }
    #[test]
    fn line_and_buffer_boundaries_are_logical_and_keep_anchor() {
        let text = lines(&["abc", "def"]);
        let anchor = Selection {
            anchor: Cursor { line: 0, column: 1 },
            cursor: Cursor { line: 0, column: 2 },
        };
        let moved = move_motion(
            &text,
            Cursor { line: 0, column: 2 },
            Some(anchor),
            Action::LineEnd,
            false,
        );
        assert_eq!(moved.cursor, Cursor { line: 0, column: 3 });
        assert_eq!(moved.selection.unwrap().anchor, anchor.anchor);
        assert_eq!(
            move_motion(
                &text,
                Cursor { line: 1, column: 1 },
                None,
                Action::BufferStart,
                false
            )
            .cursor,
            Cursor { line: 0, column: 0 }
        );
    }
    #[test]
    fn selecting_creates_anchor_and_word_motion_uses_word_run() {
        let text = lines(&["one two"]);
        let moved = move_motion(
            &text,
            Cursor { line: 0, column: 0 },
            None,
            Action::WordForward,
            true,
        );
        assert_eq!(moved.cursor, Cursor { line: 0, column: 3 });
        assert_eq!(
            moved.selection.unwrap().anchor,
            Cursor { line: 0, column: 0 }
        );
    }
}

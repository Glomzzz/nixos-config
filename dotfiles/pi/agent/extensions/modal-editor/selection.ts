// The prompt's selection: an anchor and the cursor span the text between them. A position is a
// logical line and a column in JavaScript string units, the same as the editor's own cursor.

export interface Pos {
	row: number;
	col: number;
}

export function comparePos(a: Pos, b: Pos): number {
	return a.row - b.row || a.col - b.col;
}

// The start and the end of the span, in order.
export function spanOf(anchor: Pos, cursor: Pos): [Pos, Pos] {
	return comparePos(anchor, cursor) <= 0 ? [anchor, cursor] : [cursor, anchor];
}

// True when the anchor and the cursor span some text. An anchor at the cursor selects nothing.
export function hasSelection(anchor: Pos | null, cursor: Pos): boolean {
	return anchor !== null && comparePos(anchor, cursor) !== 0;
}

// The selected text, with a newline between lines.
export function selectedText(lines: readonly string[], anchor: Pos, cursor: Pos): string {
	const [start, end] = spanOf(anchor, cursor);
	if (start.row === end.row) return (lines[start.row] ?? "").slice(start.col, end.col);
	const parts = [(lines[start.row] ?? "").slice(start.col)];
	for (let row = start.row + 1; row < end.row; row++) parts.push(lines[row] ?? "");
	parts.push((lines[end.row] ?? "").slice(0, end.col));
	return parts.join("\n");
}

// The lines with the selected text removed, and the place the text was.
export function removeSelection(lines: readonly string[], anchor: Pos, cursor: Pos): { lines: string[]; at: Pos } {
	const [start, end] = spanOf(anchor, cursor);
	const joined = (lines[start.row] ?? "").slice(0, start.col) + (lines[end.row] ?? "").slice(end.col);
	return { lines: [...lines.slice(0, start.row), joined, ...lines.slice(end.row + 1)], at: start };
}

// The selected columns [from, to) on one logical line, or null when none of it is selected. A line
// break is not a column, so a line the selection runs past is selected to its end.
export function selectedCols(lines: readonly string[], anchor: Pos, cursor: Pos, row: number): { from: number; to: number } | null {
	if (!hasSelection(anchor, cursor)) return null;
	const [start, end] = spanOf(anchor, cursor);
	if (row < start.row || row > end.row) return null;
	const len = (lines[row] ?? "").length;
	const from = row === start.row ? start.col : 0;
	const to = Math.min(row === end.row ? end.col : len, len);
	return from < to ? { from, to } : null;
}

const GRAPHEMES = new Intl.Segmenter(undefined, { granularity: "grapheme" });

// The start index of each grapheme in text.
export function graphemeStarts(text: string): number[] {
	return [...GRAPHEMES.segment(text)].map((part) => part.index);
}

// Input that replaces a selection: printable text, or a paste.
export function isTextInput(data: string): boolean {
	if (data.startsWith("\x1b[200~")) return true;
	if (data.length === 0 || data.startsWith("\x1b")) return false;
	return [...data].every((ch) => ch >= " " && ch !== "\x7f");
}

// Backspace and Delete remove a selection and nothing else.
export function isDeleteInput(data: string): boolean {
	return data === "\x7f" || data === "\x1b[3~";
}

// The motions that keep a selection: the arrows, Home, End, PgUp, and PgDn, with or without Ctrl.
const KEEPS = /^\x1b\[(?:1;\d+)?[ABCDHF]$|^\x1bO[HF]$|^\x1b\[[1456]~$/;

export function keepsSelection(data: string): boolean {
	return KEEPS.test(data);
}

// A selected cell gets a grey background. Reverse video, which the cursor uses, still shows on it.
const SELECT_ON = "\x1b[48;5;239m";
const SELECT_OFF = "\x1b[49m";

// Escape sequences in a rendered line: CSI, and the APC and OSC sequences pi-tui uses for its cursor.
const ESCAPE = /\x1b\[[0-?]*[ -/]*[@-~]|\x1b_[^\x07\x1b]*(?:\x07|\x1b\\)|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)/;
const ESCAPE_SPLIT = new RegExp("(" + ESCAPE.source + ")");

// Mark the selected cells in one rendered prompt line. selected[i] is for the i-th grapheme after the
// left padding of paddingX cells. Escape sequences pass through, and the background is set again after
// one, because a reset in the line would clear it.
export function highlightRendered(line: string, paddingX: number, selected: readonly boolean[]): string {
	let out = "";
	let cell = 0;
	let on = false;
	for (const part of line.split(ESCAPE_SPLIT)) {
		if (part === "") continue;
		if (ESCAPE.test(part)) {
			out += part;
			if (on) out += SELECT_ON;
			continue;
		}
		for (const { segment } of GRAPHEMES.segment(part)) {
			const index = cell - paddingX;
			const want = index >= 0 && index < selected.length && selected[index] === true;
			if (want !== on) {
				out += want ? SELECT_ON : SELECT_OFF;
				on = want;
			}
			out += segment;
			cell++;
		}
	}
	return on ? out + SELECT_OFF : out;
}

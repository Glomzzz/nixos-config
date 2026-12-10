// Cursor motions for the shared keys in dotfiles/motion/keys.json.  Columns are UTF-16
// offsets within a line, which matches pi's editor for ASCII text.

import { graphemeStarts } from "./selection";

export interface View {
	lines: string[];
	row: number;
	col: number;
	wordCuts?: (row: number, text: string) => readonly number[] | undefined;
}

// Where a motion puts the cursor.  A column can equal the line length (the end of the line).
export interface Target {
	row: number;
	col: number;
}

export type Motion = (view: View) => Target;

const WORD_CHAR = /[\p{L}\p{N}_]/u;

const lastRow = (view: View): number => view.lines.length - 1;
const lineAt = (view: View, row: number): string => view.lines[row] ?? "";
const clampRow = (view: View, row: number): number => Math.min(lastRow(view), Math.max(0, row));

export function offsetOf(lines: readonly string[], row: number, col: number): number {
	let offset = 0;
	for (let r = 0; r < row; r++) offset += (lines[r] ?? "").length + 1;
	return offset + col;
}

export function positionOf(lines: readonly string[], offset: number): { row: number; col: number } {
	let row = 0;
	let rest = offset;
	while (row < lines.length - 1 && rest > (lines[row] ?? "").length) {
		rest -= (lines[row] ?? "").length + 1;
		row++;
	}
	return { row, col: Math.max(0, Math.min(rest, (lines[row] ?? "").length)) };
}

// 0 for whitespace, 2 for a word character, 1 for other punctuation.
function classOf(ch: string | undefined): number {
	if (ch === undefined || /\s/.test(ch)) return 0;
	return WORD_CHAR.test(ch) ? 2 : 1;
}

// Retain the letter/number, punctuation, and whitespace runs. A cached Jieba
// cut subdivides a run; it cannot put the cursor inside a grapheme.
function wordLine(view: View, row: number) {
	const text = lineAt(view, row);
	const starts = /^[\x20-\x7e]*$/.test(text) ? undefined : graphemeStarts(text);
	const at = (i: number) => (starts ? starts[i] ?? text.length : i);
	const end = starts?.length ?? text.length;
	const cls = (i: number) => {
		const cp = text.codePointAt(at(i));
		return classOf(cp === undefined ? undefined : String.fromCodePoint(cp));
	};
	const cuts = new Set(view.wordCuts?.(row, text));
	return { at, end, cls, split: (i: number) => cuts.has(at(i)) };
}

// Start of the next word (the end of this word when Han tokens abut).
export const wordForward: Motion = (view) => {
	for (let row = view.row; row <= lastRow(view); row++) {
		const { at, end, cls, split } = wordLine(view, row);
		let i = 0;
		if (row === view.row) {
			while (i < end && at(i + 1) <= view.col) i++;
			const start = cls(i);
			if (start !== 0 && i < end) {
				i++;
				while (i < end && cls(i) === start && !split(i)) i++;
			}
		}
		while (i < end && cls(i) === 0) i++;
		if (i < end || row === lastRow(view)) return { row, col: at(i) };
	}
	return { row: view.row, col: view.col };
};

export const wordBackward: Motion = (view) => {
	for (let row = view.row; row >= 0; row--) {
		const { at, end, cls, split } = wordLine(view, row);
		let i = end - 1;
		if (row === view.row) while (i >= 0 && at(i) >= view.col) i--;
		while (i >= 0 && cls(i) === 0) i--;
		if (i < 0) continue;
		const start = cls(i);
		while (i > 0 && cls(i - 1) === start && !split(i)) i--;
		return { row, col: at(i) };
	}
	return { row: 0, col: 0 };
};

export const left: Motion = (view) => ({ row: view.row, col: Math.max(0, view.col - 1) });
export const right: Motion = (view) => ({ row: view.row, col: Math.min(lineAt(view, view.row).length, view.col + 1) });
export const down: Motion = (view) => ({ row: clampRow(view, view.row + 1), col: view.col });
export const up: Motion = (view) => ({ row: clampRow(view, view.row - 1), col: view.col });
export const lineStart: Motion = (view) => ({ row: view.row, col: 0 });
export const lineEnd: Motion = (view) => ({ row: view.row, col: lineAt(view, view.row).length });
// The first non-blank character of the line, or its end when the line is blank.
export const lineIndentStart: Motion = (view) => {
	const text = lineAt(view, view.row);
	const col = text.search(/\S/);
	return { row: view.row, col: col < 0 ? text.length : col };
};
// The end of the line's code: the prompt has no comment syntax, so this is the end before trailing blanks.
export const lineCodeEnd: Motion = (view) => ({ row: view.row, col: lineAt(view, view.row).trimEnd().length });

// The rows of the paragraph around row: the run of non-blank lines that holds it.  A blank row is its own run.
export function paragraphRows(lines: readonly string[], row: number): { first: number; last: number } {
	const blank = (r: number) => (lines[r] ?? "") === "";
	if (blank(row)) return { first: row, last: row };
	let first = row;
	let last = row;
	while (first > 0 && !blank(first - 1)) first--;
	while (last < lines.length - 1 && !blank(last + 1)) last++;
	return { first, last };
}

// A paragraph ends at a blank line, as in Vim.  At the last line it stops at its end.
export const paragraphForward: Motion = (view) => {
	let row = view.row;
	while (row < lastRow(view) && lineAt(view, row) === "") row++;
	while (row < lastRow(view) && lineAt(view, row) !== "") row++;
	return { row, col: lineAt(view, row) === "" ? 0 : lineAt(view, row).length };
};

export const paragraphBackward: Motion = (view) => {
	let row = view.row;
	while (row > 0 && lineAt(view, row) === "") row--;
	while (row > 0 && lineAt(view, row) !== "") row--;
	return { row, col: 0 };
};

export const bufferStart: Motion = () => ({ row: 0, col: 0 });
export const bufferEnd: Motion = (view) => ({ row: lastRow(view), col: lineAt(view, lastRow(view)).length });

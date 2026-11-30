// Pure Vim-style motions and operators over lines and a cursor.  Columns are
// UTF-16 offsets within a line, which matches pi's editor for ASCII text.

export interface View {
	lines: string[];
	row: number;
	col: number;
}

export type Kind = "exclusive" | "inclusive" | "linewise";

export interface Target {
	row: number;
	col: number;
	kind: Kind;
}

export type Motion = (view: View, count: number) => Target;
export type Op = "delete" | "change" | "yank";

export interface Register {
	text: string;
	linewise: boolean;
}

export interface Step {
	view: View;
	register?: Register;
	insert?: boolean;
}

const WORD_CHAR = /[\p{L}\p{N}_]/u;

const lastRow = (view: View): number => view.lines.length - 1;
const lineAt = (view: View, row: number): string => view.lines[row] ?? "";
const clampRow = (view: View, row: number): number => Math.min(lastRow(view), Math.max(0, row));

export function firstNonBlank(line: string): number {
	const index = line.search(/\S/);
	return index === -1 ? Math.max(0, line.length - 1) : index;
}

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

// 0 for whitespace, 2 for a word character, 1 for other punctuation.  In a big
// word (W, B, E) every non-blank character is class 1.
function classOf(ch: string | undefined, big: boolean): number {
	if (ch === undefined || /\s/.test(ch)) return 0;
	if (big) return 1;
	return WORD_CHAR.test(ch) ? 2 : 1;
}

// Start of the next word, or the end of the text when there is none.
function nextWordStart(text: string, offset: number, big: boolean): number {
	const n = text.length;
	let i = offset;
	const start = classOf(text[i], big);
	if (start !== 0) while (i < n && classOf(text[i], big) === start) i++;
	while (i < n && classOf(text[i], big) === 0) i++;
	return i;
}

function prevWordStart(text: string, offset: number, big: boolean): number {
	if (offset <= 0) return 0;
	let i = offset - 1;
	while (i > 0 && classOf(text[i], big) === 0) i--;
	const cls = classOf(text[i], big);
	if (cls !== 0) while (i > 0 && classOf(text[i - 1], big) === cls) i--;
	return i;
}

function nextWordEnd(text: string, offset: number, big: boolean): number {
	const n = text.length;
	let i = offset + 1;
	if (i >= n) return Math.max(0, n - 1);
	while (i < n && classOf(text[i], big) === 0) i++;
	if (i >= n) return n - 1;
	const cls = classOf(text[i], big);
	while (i + 1 < n && classOf(text[i + 1], big) === cls) i++;
	return i;
}

const wordMotion = (step: (text: string, offset: number, big: boolean) => number, big: boolean, kind: Kind): Motion =>
	(view, count) => {
		const text = view.lines.join("\n");
		let offset = offsetOf(view.lines, view.row, view.col);
		for (let i = 0; i < count; i++) offset = step(text, offset, big);
		const at = positionOf(view.lines, offset);
		return { row: at.row, col: at.col, kind };
	};

export const left: Motion = (view, count) => ({ row: view.row, col: Math.max(0, view.col - count), kind: "exclusive" });
export const right: Motion = (view, count) => ({
	row: view.row,
	col: Math.min(lineAt(view, view.row).length, view.col + count),
	kind: "exclusive",
});
export const down: Motion = (view, count) => ({ row: clampRow(view, view.row + count), col: view.col, kind: "linewise" });
export const up: Motion = (view, count) => ({ row: clampRow(view, view.row - count), col: view.col, kind: "linewise" });
export const lineStart: Motion = (view) => ({ row: view.row, col: 0, kind: "exclusive" });
export const firstChar: Motion = (view) => ({ row: view.row, col: firstNonBlank(lineAt(view, view.row)), kind: "exclusive" });
export const lineEnd: Motion = (view, count) => {
	const row = clampRow(view, view.row + count - 1);
	return { row, col: Math.max(0, lineAt(view, row).length - 1), kind: "inclusive" };
};

export const wordForward = wordMotion(nextWordStart, false, "exclusive");
export const WORDForward = wordMotion(nextWordStart, true, "exclusive");
export const wordBackward = wordMotion(prevWordStart, false, "exclusive");
export const WORDBackward = wordMotion(prevWordStart, true, "exclusive");
export const wordEnd = wordMotion(nextWordEnd, false, "inclusive");
export const WORDEnd = wordMotion(nextWordEnd, true, "inclusive");

// A paragraph ends at a blank line, as in Vim.  At the last line it stops at its end.
export const paragraphForward: Motion = (view, count) => {
	let row = view.row;
	for (let i = 0; i < count; i++) {
		let r = row;
		while (r < lastRow(view) && lineAt(view, r) === "") r++;
		while (r < lastRow(view) && lineAt(view, r) !== "") r++;
		row = r;
	}
	const blank = lineAt(view, row) === "";
	return { row, col: blank ? 0 : lineAt(view, row).length, kind: "exclusive" };
};

export const paragraphBackward: Motion = (view, count) => {
	let row = view.row;
	for (let i = 0; i < count; i++) {
		let r = row;
		while (r > 0 && lineAt(view, r) === "") r--;
		while (r > 0 && lineAt(view, r) !== "") r--;
		row = r;
	}
	return { row, col: 0, kind: "exclusive" };
};

export const bufferStart: Motion = (view, count) => {
	const row = clampRow(view, count - 1);
	return { row, col: firstNonBlank(lineAt(view, row)), kind: "linewise" };
};

export const bufferEnd: Motion = (view, count) => {
	const row = count > 1 ? clampRow(view, count - 1) : lastRow(view);
	return { row, col: firstNonBlank(lineAt(view, row)), kind: "linewise" };
};

// The editor has no viewport, so page moves go by a fixed number of lines.
export const halfPageDown: Motion = (view, count) => ({ row: clampRow(view, view.row + 10 * count), col: view.col, kind: "linewise" });
export const halfPageUp: Motion = (view, count) => ({ row: clampRow(view, view.row - 10 * count), col: view.col, kind: "linewise" });
export const pageDown: Motion = (view, count) => ({ row: clampRow(view, view.row + 20 * count), col: view.col, kind: "linewise" });
export const pageUp: Motion = (view, count) => ({ row: clampRow(view, view.row - 20 * count), col: view.col, kind: "linewise" });

function compare(a: { row: number; col: number }, b: { row: number; col: number }): number {
	return a.row - b.row || a.col - b.col;
}

// Apply an operator to the text from the cursor to target.
export function operateOn(op: Op, view: View, target: Target): Step {
	const { lines, row, col } = view;
	if (target.kind === "linewise") {
		const first = Math.min(row, target.row);
		const last = Math.max(row, target.row);
		const removed = lines.slice(first, last + 1);
		const register: Register = { text: removed.join("\n"), linewise: true };
		if (op === "yank") return { view, register };
		if (op === "change") {
			return { view: { lines: [...lines.slice(0, first), "", ...lines.slice(last + 1)], row: first, col: 0 }, register, insert: true };
		}
		const rest = [...lines.slice(0, first), ...lines.slice(last + 1)];
		const next = rest.length > 0 ? rest : [""];
		const at = Math.min(first, next.length - 1);
		return { view: { lines: next, row: at, col: firstNonBlank(next[at] ?? "") }, register };
	}
	const from = { row, col };
	const forward = compare(from, target) <= 0;
	const start = forward ? from : target;
	const end = forward ? target : from;
	const a = offsetOf(lines, start.row, start.col);
	const b = offsetOf(lines, end.row, end.col) + (forward && target.kind === "inclusive" ? 1 : 0);
	const text = lines.join("\n");
	const register: Register = { text: text.slice(a, b), linewise: false };
	if (op === "yank") return { view: { lines, row: start.row, col: start.col }, register };
	const next = (text.slice(0, a) + text.slice(b)).split("\n");
	const at = positionOf(next, a);
	return { view: { lines: next, row: at.row, col: at.col }, register, insert: op === "change" };
}

// Put the register after the cursor (p) or before it (P).
export function paste(view: View, register: Register, after: boolean): Step {
	const { lines, row, col } = view;
	if (register.linewise) {
		const at = after ? row + 1 : row;
		const pasted = register.text.split("\n");
		const next = [...lines.slice(0, at), ...pasted, ...lines.slice(at)];
		return { view: { lines: next, row: at, col: firstNonBlank(pasted[0] ?? "") } };
	}
	const column = after && lineAt(view, row).length > 0 ? col + 1 : col;
	const offset = offsetOf(lines, row, column);
	const text = lines.join("\n");
	const next = (text.slice(0, offset) + register.text + text.slice(offset)).split("\n");
	const at = positionOf(next, Math.max(offset, offset + register.text.length - 1));
	return { view: { lines: next, row: at.row, col: at.col } };
}

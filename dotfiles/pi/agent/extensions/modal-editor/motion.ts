// Cursor motions for the shared keys in dotfiles/motion/keys.json.  Columns are UTF-16
// offsets within a line, which matches pi's editor for ASCII text.

export interface View {
	lines: string[];
	row: number;
	col: number;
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

// Start of the next word, or the end of the text when there is none.
function nextWordStart(text: string, offset: number): number {
	const n = text.length;
	let i = offset;
	const start = classOf(text[i]);
	if (start !== 0) while (i < n && classOf(text[i]) === start) i++;
	while (i < n && classOf(text[i]) === 0) i++;
	return i;
}

function prevWordStart(text: string, offset: number): number {
	if (offset <= 0) return 0;
	let i = offset - 1;
	while (i > 0 && classOf(text[i]) === 0) i--;
	const cls = classOf(text[i]);
	if (cls !== 0) while (i > 0 && classOf(text[i - 1]) === cls) i--;
	return i;
}

const wordMotion =
	(step: (text: string, offset: number) => number): Motion =>
	(view) => {
		const text = view.lines.join("\n");
		return positionOf(view.lines, step(text, offsetOf(view.lines, view.row, view.col)));
	};

export const left: Motion = (view) => ({ row: view.row, col: Math.max(0, view.col - 1) });
export const right: Motion = (view) => ({ row: view.row, col: Math.min(lineAt(view, view.row).length, view.col + 1) });
export const down: Motion = (view) => ({ row: clampRow(view, view.row + 1), col: view.col });
export const up: Motion = (view) => ({ row: clampRow(view, view.row - 1), col: view.col });
export const lineStart: Motion = (view) => ({ row: view.row, col: 0 });
export const lineEnd: Motion = (view) => ({ row: view.row, col: lineAt(view, view.row).length });
export const wordForward = wordMotion(nextWordStart);
export const wordBackward = wordMotion(prevWordStart);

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

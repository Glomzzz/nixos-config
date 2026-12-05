import { actionFor, actionsFor, type Keymap } from "./keymap";
import * as motion from "./motion";
import type { Motion, Target, View } from "./motion";
import { hasSelection, type Pos } from "./selection";

export type Outcome =
	| { kind: "send" }
	| { kind: "none" }
	| { kind: "view"; view: View; anchor: Pos | null }
	| { kind: "clear" }
	| { kind: "quit" }
	| { kind: "deselect" }
	| { kind: "copy" }
	| { kind: "cut" };

const SEND: Outcome = { kind: "send" };
const NONE: Outcome = { kind: "none" };

// Cursor motions by action name.
const MOTIONS: Record<string, Motion> = {
	"char-left": motion.left,
	"char-right": motion.right,
	"line-down": motion.down,
	"line-up": motion.up,
	"word-forward": motion.wordForward,
	"word-backward": motion.wordBackward,
	"paragraph-forward": motion.paragraphForward,
	"paragraph-backward": motion.paragraphBackward,
	"line-start": motion.lineStart,
	"line-end": motion.lineEnd,
	"buffer-start": motion.bufferStart,
	"buffer-end": motion.bufferEnd,
};

// A Shift key on a motion: C-S-h is C-h with Shift, M-H is M-h with Shift, and C-M-S-h is C-M-h with Shift.  The base key is the
// notation keys.json lists.
function unshift(key: string): { base: string; shift: boolean } {
	const ctrlAlt = /^C-M-S-([a-z])$/.exec(key);
	if (ctrlAlt) return { base: "C-M-" + ctrlAlt[1]!, shift: true };
	const ctrl = /^C-S-([a-z])$/.exec(key);
	if (ctrl) return { base: "C-" + ctrl[1], shift: true };
	const meta = /^M-([A-Z])$/.exec(key);
	if (meta) return { base: "M-" + meta[1]!.toLowerCase(), shift: true };
	return { base: key, shift: false };
}

// The prompt's keys.  The shared motion keys move the cursor, and with Shift they also select.  Clear
// (Ctrl+G) ends a selection, or clears the text when there is none.  Copy (Ctrl+C) and cut (Ctrl+X) act
// on a selection.  Every other key goes to pi.
export class ModalController {
	constructor(private readonly keymap: () => Keymap) {}

	// key is the notation from parseKey(data), or null for text pi should handle.  anchor is where the
	// selection starts, or null when nothing is selected.
	handle(key: string | null, view: View, anchor: Pos | null = null): Outcome {
		if (key === null) return SEND;
		const keymap = this.keymap();
		const { base, shift } = unshift(key);
		const cursor = { row: view.row, col: view.col };
		const selecting = hasSelection(anchor, cursor);
		if (!shift) {
			const actions = actionsFor(keymap, "default", base);
			if (actions.includes("clear") || actions.includes("quit")) {
				if (selecting && actions.includes("clear")) return { kind: "deselect" };
				return clearOrQuit(view, actions);
			}
			if (selecting && key === "C-c") return { kind: "copy" };
			if (selecting && key === "C-x") return { kind: "cut" };
		}
		const action = actionFor(keymap, "default", base);
		const move = action === undefined ? undefined : MOTIONS[action];
		if (move === undefined) return SEND;
		// A Shift motion starts a selection at the cursor, unless one is already running.
		return { kind: "view", view: moveTo(move(view), view), anchor: shift ? (anchor ?? cursor) : anchor };
	}
}

// Clear (Ctrl+G) clears the prompt when it has text.  Quit (Ctrl+Q) quits when the prompt is empty.
// Each does nothing in the other case.
function clearOrQuit(view: View, actions: string[]): Outcome {
	const hasText = view.lines.join("\n").length > 0;
	if (hasText) return actions.includes("clear") ? { kind: "clear" } : NONE;
	return actions.includes("quit") ? { kind: "quit" } : NONE;
}

// The cursor goes to target, held to the end of its line.
function moveTo(target: Target, view: View): View {
	const len = (view.lines[target.row] ?? "").length;
	return { lines: view.lines, row: target.row, col: Math.min(target.col, len) };
}

// Walk a base editor's cursor to (row, col) with its own arrow keys.  Up and down go first, one
// visual line per key; then left or right, from wherever the vertical walk ended.  Each walk stops
// when a key makes no progress, and its length follows the distance, not the text size.
export interface CursorWalker {
	cursor(): { line: number; col: number };
	arrow(key: "up" | "down" | "left" | "right"): void;
}

export function walkCursor(walker: CursorWalker, lines: string[], row: number, col: number): void {
	const lineBound = lines.join("").length + lines.length + 4;
	let at = walker.cursor();
	for (let steps = 0; at.line !== row && steps < lineBound; steps++) {
		walker.arrow(at.line > row ? "up" : "down");
		const next = walker.cursor();
		if (next.line === at.line && next.col === at.col) break;
		at = next;
	}
	const colBound = Math.abs(col - at.col) * 2 + 4;
	for (let steps = 0; at.col !== col && steps < colBound; steps++) {
		walker.arrow(at.col > col ? "left" : "right");
		const next = walker.cursor();
		if (next.line === at.line && next.col === at.col) break;
		at = next;
	}
}

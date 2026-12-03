import { actionFor, actionsFor, type Keymap } from "./keymap";
import * as motion from "./motion";
import type { Motion, Target, View } from "./motion";

export type Outcome =
	| { kind: "send" }
	| { kind: "none" }
	| { kind: "view"; view: View }
	| { kind: "clear" }
	| { kind: "quit" };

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

// The prompt's keys.  The shared motion keys move the cursor, clear clears the text, and quit
// quits on an empty prompt.  Every other key goes to pi.
export class ModalController {
	constructor(private readonly keymap: () => Keymap) {}

	// key is the notation from parseKey(data), or null for text pi should handle.
	handle(key: string | null, view: View): Outcome {
		if (key === null) return SEND;
		const keymap = this.keymap();
		const actions = actionsFor(keymap, "default", key);
		if (actions.includes("clear") || actions.includes("quit")) return clearOrQuit(view, actions);
		const action = actionFor(keymap, "default", key);
		const move = action === undefined ? undefined : MOTIONS[action];
		return move === undefined ? SEND : moveTo(move(view), view);
	}
}

// Clear (Ctrl+G) clears the prompt when it has text.  Quit (Ctrl+Q) quits when the prompt is
// empty.  Each does nothing in the other case.
function clearOrQuit(view: View, actions: string[]): Outcome {
	const hasText = view.lines.join("\n").length > 0;
	if (hasText) return actions.includes("clear") ? { kind: "clear" } : NONE;
	return actions.includes("quit") ? { kind: "quit" } : NONE;
}

// The cursor goes to target, held to the end of its line.
function moveTo(target: Target, view: View): Outcome {
	const len = (view.lines[target.row] ?? "").length;
	return { kind: "view", view: { lines: view.lines, row: target.row, col: Math.min(target.col, len) } };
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

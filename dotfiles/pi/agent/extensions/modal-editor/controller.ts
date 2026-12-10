import { actionFor, actionsFor, type Keymap } from "./keymap";
import * as motion from "./motion";
import type { Motion, Target, View } from "./motion";
import { hasSelection, type Pos } from "./selection";

export type Outcome =
	| { kind: "send" }
	| { kind: "none" }
	| { kind: "view"; view: View; anchor: Pos | null }
	| { kind: "keys"; data: string[] }
	| { kind: "clear" }
	| { kind: "quit" }
	| { kind: "deselect" }
	| { kind: "copy" }
	| { kind: "cut" }
	| { kind: "remove" }
	| { kind: "copy-line" }
	| { kind: "cut-line"; data: string[] };

const SEND: Outcome = { kind: "send" };
const NONE: Outcome = { kind: "none" };

// Cursor motions by action name (ryzome docs/keymap/standard.md, Motion).
const MOTIONS: Record<string, Motion> = {
	"char-left": motion.left,
	"char-right": motion.right,
	"line-down": motion.down,
	"line-up": motion.up,
	"word-forward": motion.wordForward,
	"word-backward": motion.wordBackward,
	"paragraph-forward": motion.paragraphForward,
	"paragraph-backward": motion.paragraphBackward,
	"line-indent-start": motion.lineIndentStart,
	"line-code-end": motion.lineCodeEnd,
	"line-start": motion.lineStart,
	"line-end": motion.lineEnd,
	"buffer-start": motion.bufferStart,
	"buffer-end": motion.bufferEnd,
};

// What keyd's selection layer sends for each motion (dotfiles/motion/keyd.json, motion): the Shift form of
// these keys extends the selection by that motion.  Page keys select to the ends of the prompt.
const SELECT_KEYS: Record<string, Motion> = {
	"S-<left>": motion.left,
	"S-<right>": motion.right,
	"S-<up>": motion.up,
	"S-<down>": motion.down,
	"C-S-<left>": motion.wordBackward,
	"C-S-<right>": motion.wordForward,
	"C-S-<up>": motion.paragraphBackward,
	"C-S-<down>": motion.paragraphForward,
	"S-<home>": motion.lineIndentStart,
	"S-<end>": motion.lineEnd,
	"C-S-<home>": motion.bufferStart,
	"C-S-<end>": motion.bufferEnd,
	"S-<prior>": motion.bufferStart,
	"S-<next>": motion.bufferEnd,
};

// Actions that pi's editor already has: the key pi-tui knows for each is sent in its place.  The deletion keys
// fill pi's own kill ring, not the system clipboard (decision 0021).
const PI_KEYS: Record<string, string[]> = {
	"page-up": ["\x1b[5~"],
	"page-down": ["\x1b[6~"],
	"delete-char-backward": ["\x7f"],
	"delete-char-forward": ["\x1b[3~"],
	"delete-word-backward": ["\x1b\x7f"],
	"delete-word-forward": ["\x1b[3;3~"],
	"delete-to-line-start": ["\x15"],
	"delete-to-line-end": ["\x0b"],
};

// Actions whose chord goes to pi unchanged: pi binds it itself (keybindings.json), or another extension does
// (C-l opens the transcript).
const PASS = new Set(["paste", "undo", "region-content"]);

// The prompt's keys.  Every chord keys.json lists runs its action here or does nothing, so pi's own key on the
// same chord does not fire by surprise; other keys go to pi.  The selection runs from an anchor to the
// cursor.  M-SPC sets or drops the anchor, and the Shift arrows that keyd's selection layer sends extend it.
// With an anchor, plain motions extend it too.
export class ModalController {
	constructor(private readonly keymap: () => Keymap) {}

	// key is the notation from parseKey(data), or null for text pi should handle.  anchor is where the
	// selection starts, or null when nothing is selected.
	handle(key: string | null, view: View, anchor: Pos | null = null): Outcome {
		if (key === null) return SEND;
		const keymap = this.keymap();
		const cursor = { row: view.row, col: view.col };
		const selecting = hasSelection(anchor, cursor);
		const select = SELECT_KEYS[key];
		if (select !== undefined) return { kind: "view", view: moveTo(select(view), view), anchor: anchor ?? cursor };
		if (key === "<escape>" && anchor !== null) return { kind: "deselect" };

		const actions = actionsFor(keymap, "default", key);
		if (actions.includes("clear") || actions.includes("quit")) {
			if (anchor !== null && actions.includes("clear")) return { kind: "deselect" };
			return clearOrQuit(view, actions);
		}
		const action = actionFor(keymap, "default", key);
		if (action === undefined) return SEND;
		const move = MOTIONS[action];
		if (move !== undefined) return { kind: "view", view: moveTo(move(view), view), anchor };
		if (PASS.has(action)) return SEND;
		const keys = PI_KEYS[action];
		// With a selection, a deletion key removes the selection.
		if (keys !== undefined) return selecting && action.startsWith("delete-") ? { kind: "remove" } : { kind: "keys", data: keys };
		switch (action) {
			case "copy":
				return selecting ? { kind: "copy" } : { kind: "copy-line" };
			case "cut":
				return selecting ? { kind: "cut" } : { kind: "cut-line", data: deleteLineKeys(view) };
			case "select-toggle":
				return anchor !== null ? { kind: "deselect" } : { kind: "view", view, anchor: cursor };
			case "select-line":
				return selectRows(view, view.row, view.row);
			case "select-paragraph": {
				const { first, last } = motion.paragraphRows(view.lines, view.row);
				return selectRows(view, first, last);
			}
			case "select-all":
				return selectRows(view, 0, view.lines.length - 1);
			case "delete-line":
				return selecting ? { kind: "remove" } : { kind: "keys", data: deleteLineKeys(view) };
			case "palette":
				// pi lists its commands when the prompt starts with a slash.
				return view.lines.join("\n").length === 0 ? { kind: "keys", data: ["/"] } : NONE;
			default:
				return NONE;
		}
	}
}

// Clear (Ctrl+G) clears the prompt when it has text.  Quit (Ctrl+Q) quits when the prompt is empty.
// Each does nothing in the other case.
function clearOrQuit(view: View, actions: string[]): Outcome {
	const hasText = view.lines.join("\n").length > 0;
	if (hasText) return actions.includes("clear") ? { kind: "clear" } : NONE;
	return actions.includes("quit") ? { kind: "quit" } : NONE;
}

// Select rows first to last: the anchor at the start of first, the cursor at the end of last.
function selectRows(view: View, first: number, last: number): Outcome {
	const end = (view.lines[last] ?? "").length;
	return { kind: "view", view: { lines: view.lines, row: last, col: end }, anchor: { row: first, col: 0 } };
}

// pi-tui keys that delete the cursor's line with its line break: Home, delete to the line end, then join the
// next line (Delete) or, on the last line, the previous one (Backspace).
function deleteLineKeys(view: View): string[] {
	const keys = ["\x1b[H", "\x0b"];
	if (view.row < view.lines.length - 1) keys.push("\x1b[3~");
	else if (view.row > 0) keys.push("\x7f");
	return keys;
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

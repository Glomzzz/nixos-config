import { actionFor, actionsFor, hasPrefix, type Keymap } from "./keymap";
import * as vim from "./vim";
import type { Motion, Op } from "./vim";

export type Mode = "normal" | "insert";
export type Outcome =
	| { kind: "send" }
	| { kind: "none" }
	| { kind: "view"; view: vim.View; mode: Mode }
	| { kind: "clear" }
	| { kind: "quit" };

const SEND: Outcome = { kind: "send" };
const NONE: Outcome = { kind: "none" };
const MAX_UNDO = 100;

// Motions by action name.  Insert-mode word and paragraph moves reuse them.
const MOTIONS: Record<string, Motion> = {
	"char-left": vim.left,
	"char-right": vim.right,
	"line-down": vim.down,
	"line-up": vim.up,
	"word-forward": vim.wordForward,
	"word-backward": vim.wordBackward,
	"word-end": vim.wordEnd,
	"WORD-forward": vim.WORDForward,
	"WORD-backward": vim.WORDBackward,
	"WORD-end": vim.WORDEnd,
	"ctrl-word-forward": vim.wordForward,
	"ctrl-word-backward": vim.wordBackward,
	"line-start": vim.lineStart,
	"first-non-blank": vim.firstChar,
	"line-end": vim.lineEnd,
	"paragraph-forward": vim.paragraphForward,
	"paragraph-backward": vim.paragraphBackward,
	"buffer-start": vim.bufferStart,
	"buffer-end": vim.bufferEnd,
	"half-page-down": vim.halfPageDown,
	"half-page-up": vim.halfPageUp,
	"page-down": vim.pageDown,
	"page-up": vim.pageUp,
	"insert-word-forward": vim.wordForward,
	"insert-word-backward": vim.wordBackward,
};

const OPERATORS: Record<string, Op> = {
	"operator-delete": "delete",
	"operator-change": "change",
	"operator-yank": "yank",
};

// Word motions that stop at the end of a line when an operator uses them, as in Vim.
const WORD_MOTIONS = new Set(["word-forward", "WORD-forward", "ctrl-word-forward"]);

// Keys Normal mode leaves to pi: copy, cut, paste, undo, cancel, and submit.
const PASS_THROUGH = new Set(["C-c", "C-x", "C-v", "C-z", "C-g", "<enter>"]);

// Insert keys that pi's own editor would run (line start and end), turned off here.
const INSERT_OFF = new Set(["C-a", "C-e"]);

function clampNormal(view: vim.View): vim.View {
	const len = (view.lines[view.row] ?? "").length;
	return { ...view, col: Math.max(0, Math.min(view.col, len - 1)) };
}

function sameText(a: vim.View, b: vim.View): boolean {
	return a.lines.length === b.lines.length && a.lines.every((line, i) => line === b.lines[i]);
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

// Modal state for one editor: Insert passes keys to pi except the cursor keys
// of the shared layout; Normal runs Vim motions, operators, and edits itself.
export class ModalController {
	mode: Mode = "insert";
	private count = 0;
	private op: Op | null = null;
	private opCount = 1;
	private pendingG = false;
	private register: vim.Register | null = null;
	private undoStack: vim.View[] = [];

	constructor(private readonly keymap: () => Keymap) {}

	// key is the notation from parseKey(data), or null for text pi should handle.
	handle(data: string, key: string | null, view: vim.View, busy: boolean): Outcome {
		if (key !== null) {
			const actions = actionsFor(this.keymap(), this.mode, key);
			if (actions.includes("clear") || actions.includes("quit")) return this.clearOrQuit(view, actions);
		}
		return this.mode === "insert" ? this.insert(data, key, view, busy) : this.normal(data, key, view, busy);
	}

	// Ctrl+Q: clear the prompt when it has text, otherwise quit pi.
	private clearOrQuit(view: vim.View, actions: string[]): Outcome {
		this.reset();
		const hasText = view.lines.join("\n").length > 0;
		if (hasText) return actions.includes("clear") ? { kind: "clear" } : NONE;
		return actions.includes("quit") ? { kind: "quit" } : NONE;
	}

	private insert(_data: string, key: string | null, view: vim.View, busy: boolean): Outcome {
		if (key === "<escape>") {
			// While the agent runs, Escape goes to pi and interrupts it.
			if (busy) return SEND;
			this.mode = "normal";
			return { kind: "view", view: { ...view, col: Math.max(0, view.col - 1) }, mode: "normal" };
		}
		if (key !== null && INSERT_OFF.has(key)) return NONE;
		const action = key === null ? undefined : actionFor(this.keymap(), "insert", key);
		if (action === "insert-buffer-start") return this.moved({ ...view, row: 0, col: 0 });
		if (action === "line-end") return this.moved({ ...view, col: (view.lines[view.row] ?? "").length });
		if (action === "insert-buffer-end") {
			const row = view.lines.length - 1;
			return this.moved({ ...view, row, col: (view.lines[row] ?? "").length });
		}
		const motion = action === undefined ? undefined : MOTIONS[action];
		if (motion === undefined) return SEND;
		const target = motion(view, 1);
		const len = (view.lines[target.row] ?? "").length;
		return this.moved({ lines: view.lines, row: target.row, col: Math.min(target.col, len) });
	}

	private normal(data: string, key: string | null, view: vim.View, busy: boolean): Outcome {
		const keymap = this.keymap();
		if (key === "<escape>") {
			this.reset();
			return busy ? SEND : NONE;
		}
		if (key === null) {
			// Pasted text goes straight into the editor, in Insert mode.
			if (data.length > 1) {
				this.reset();
				this.mode = "insert";
				return SEND;
			}
			return NONE;
		}
		if (key === "<enter>" || PASS_THROUGH.has(key)) {
			this.reset();
			return SEND;
		}
		if (!this.pendingG && (/^[1-9]$/.test(key) || (key === "0" && this.count > 0))) {
			this.count = this.count * 10 + Number(key);
			return NONE;
		}
		if (this.pendingG) {
			this.pendingG = false;
			const action = actionFor(keymap, "normal", "g" + key);
			return action === undefined ? this.abort() : this.dispatch(action, view);
		}
		if (key === "g" && hasPrefix(keymap, "normal", "g")) {
			this.pendingG = true;
			return NONE;
		}
		const action = actionFor(keymap, "normal", key);
		return action === undefined ? this.abort() : this.dispatch(action, view);
	}

	private dispatch(action: string, view: vim.View): Outcome {
		const count = this.count || 1;
		this.count = 0;
		const op = OPERATORS[action];
		if (op !== undefined) {
			// A second operator key (dd, cc, yy) works on whole lines.
			if (this.op === op) {
				const total = this.opCount * count;
				this.reset();
				const row = Math.min(view.lines.length - 1, view.row + total - 1);
				return this.operate(op, view, { row, col: 0, kind: "linewise" });
			}
			this.op = op;
			this.opCount = count;
			return NONE;
		}
		const motion = MOTIONS[action];
		if (motion !== undefined && this.op !== null) {
			const pending = this.op;
			const total = this.opCount * count;
			this.reset();
			let target = action === "word-forward" && pending === "change" ? vim.wordEnd(view, total) : motion(view, total);
			if (WORD_MOTIONS.has(action) && target.kind === "exclusive" && target.row > view.row && target.col === 0) {
				const previous = target.row - 1;
				target = { row: previous, col: (view.lines[previous] ?? "").length, kind: "exclusive" };
			}
			return this.operate(pending, view, target);
		}
		if (motion !== undefined) {
			const target = motion(view, count);
			const len = (view.lines[target.row] ?? "").length;
			return { kind: "view", view: { lines: view.lines, row: target.row, col: Math.max(0, Math.min(target.col, len - 1)) }, mode: "normal" };
		}
		// Any other command cancels an operator that is waiting for a motion.
		this.reset();
		return this.edit(action, view, count);
	}

	private edit(action: string, view: vim.View, count: number): Outcome {
		const { lines, row, col } = view;
		const len = (lines[row] ?? "").length;
		switch (action) {
			case "delete-char":
				return this.operate("delete", view, { row, col: Math.min(len, col + count), kind: "exclusive" });
			case "delete-char-before":
				return this.operate("delete", view, { row, col: Math.max(0, col - count), kind: "exclusive" });
			case "delete-to-end":
				return this.operate("delete", view, { row, col: len, kind: "exclusive" });
			case "change-to-end":
				return this.operate("change", view, { row, col: len, kind: "exclusive" });
			case "yank-line":
				return this.operate("yank", view, { row: Math.min(lines.length - 1, row + count - 1), col: 0, kind: "linewise" });
			case "paste-after":
				return this.paste(view, true, count);
			case "paste-before":
				return this.paste(view, false, count);
			case "undo":
				return this.restore();
			case "insert-before":
				return this.moved(view);
			case "insert-after":
				return this.moved({ ...view, col: Math.min(len, col + 1) });
			case "insert-line-start":
				return this.moved({ ...view, col: vim.firstNonBlank(lines[row] ?? "") });
			case "insert-line-end":
				return this.moved({ ...view, col: len });
			case "open-below":
				return this.openLine(view, row + 1);
			case "open-above":
				return this.openLine(view, row);
			default:
				return NONE;
		}
	}

	private operate(op: Op, view: vim.View, target: vim.Target): Outcome {
		const step = vim.operateOn(op, view, target);
		if (step.register !== undefined && step.register.text !== "") this.register = step.register;
		if (step.insert === true) {
			this.remember(view);
			this.mode = "insert";
			return { kind: "view", view: step.view, mode: "insert" };
		}
		if (!sameText(step.view, view)) this.remember(view);
		return { kind: "view", view: clampNormal(step.view), mode: "normal" };
	}

	private paste(view: vim.View, after: boolean, count: number): Outcome {
		if (this.register === null) return NONE;
		this.remember(view);
		let current = view;
		for (let i = 0; i < count; i++) current = vim.paste(current, this.register, after).view;
		return { kind: "view", view: clampNormal(current), mode: "normal" };
	}

	private openLine(view: vim.View, at: number): Outcome {
		this.remember(view);
		const lines = [...view.lines.slice(0, at), "", ...view.lines.slice(at)];
		this.mode = "insert";
		return { kind: "view", view: { lines, row: at, col: 0 }, mode: "insert" };
	}

	private restore(): Outcome {
		const previous = this.undoStack.pop();
		if (previous === undefined) return NONE;
		return { kind: "view", view: clampNormal(previous), mode: "normal" };
	}

	private moved(view: vim.View): Outcome {
		this.mode = "insert";
		return { kind: "view", view, mode: "insert" };
	}

	private remember(view: vim.View): void {
		this.undoStack.push({ lines: [...view.lines], row: view.row, col: view.col });
		if (this.undoStack.length > MAX_UNDO) this.undoStack.shift();
	}

	private abort(): Outcome {
		this.reset();
		return NONE;
	}

	private reset(): void {
		this.count = 0;
		this.op = null;
		this.opCount = 1;
		this.pendingG = false;
	}
}

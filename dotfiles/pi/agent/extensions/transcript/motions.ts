// Cursor motions for the /transcript view.  The view is a list of rows, so the cursor is a row
// and a column in that row's text.  The motions are the shared ones in dotfiles/motion/keys.json,
// run by the non-modal motion module (../modal-editor/motion.ts).
import * as motion from "../modal-editor/motion";
import type { Motion, View } from "../modal-editor/motion";
import { graphemeStarts } from "../modal-editor/selection";

export interface Cursor {
	row: number;
	col: number;
}

// The shared motion actions the view runs, by action name.
const SHARED_MOTIONS: Record<string, Motion> = {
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

/** Every action applyMotion runs. */
export const MOTION_ACTIONS: string[] = Object.keys(SHARED_MOTIONS);

/** Keep a cursor on a character of its row, as Normal mode does.  An empty row has column 0. */
export function clampCursor(lines: readonly string[], cursor: Cursor): Cursor {
	const row = Math.min(Math.max(0, cursor.row), Math.max(0, lines.length - 1));
	const len = (lines[row] ?? "").length;
	return { row, col: Math.min(Math.max(0, cursor.col), Math.max(0, len - 1)) };
}

/** The cursor after one motion, or null when the action is not a motion here. */
export function applyMotion(action: string, lines: readonly string[], cursor: Cursor, wordCuts?: View["wordCuts"]): Cursor | null {
	const move = SHARED_MOTIONS[action];
	if (move === undefined) return null;
	const cur = clampCursor(lines, cursor);
	const target = move({ lines: lines as string[], row: cur.row, col: cur.col, wordCuts });
	const clipped = clampCursor(lines, target);
	// If a word motion reaches past the row, clip to the last whole grapheme.
	if (action.startsWith("word-") && target.col !== clipped.col) {
		clipped.col = graphemeStarts(lines[clipped.row] ?? "").at(-1) ?? 0;
	}
	return clipped;
}

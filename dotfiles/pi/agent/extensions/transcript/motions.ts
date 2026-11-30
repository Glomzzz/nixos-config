// Cursor motions for the /transcript view.  The view is a list of rows, so the cursor
// is a row and a column in that row's text.  Word, line, and paragraph motions are the
// modal editor's Vim motions (../modal-editor/vim.ts).  The action names are the ones in
// dotfiles/motion/keys.json, so the view and the other programs share one list of keys.
import * as vim from "../modal-editor/vim";

export interface Cursor {
	row: number;
	col: number;
}

/** The rows on screen: the first one shown, and how many fit. */
export interface Screen {
	top: number;
	body: number;
}

const VIM_MOTIONS: Record<string, vim.Motion> = {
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
};

/** Motions that depend on the screen, not only the text. */
const SCREEN_MOTIONS = ["half-page-down", "half-page-up", "page-down", "page-up", "screen-top", "screen-middle", "screen-bottom"];

/** Every action applyMotion runs.  Line scrolling (line-scroll-down and -up) is the view's. */
export const MOTION_ACTIONS: string[] = Object.keys(VIM_MOTIONS).concat(SCREEN_MOTIONS);

/** Keep a cursor on a character of its row, as Normal mode does.  An empty row has column 0. */
export function clampCursor(lines: readonly string[], cursor: Cursor): Cursor {
	const row = Math.min(Math.max(0, cursor.row), Math.max(0, lines.length - 1));
	const len = (lines[row] ?? "").length;
	return { row, col: Math.min(Math.max(0, cursor.col), Math.max(0, len - 1)) };
}

/** The cursor after one motion, or null when the action is not a cursor motion here. */
export function applyMotion(action: string, lines: readonly string[], cursor: Cursor, screen: Screen): Cursor | null {
	const cur = clampCursor(lines, cursor);
	const body = Math.max(1, screen.body);
	const half = Math.max(1, Math.floor(body / 2));
	const page = Math.max(1, body - 1);
	const bottom = Math.min(screen.top + body - 1, Math.max(0, lines.length - 1));
	const at = (row: number, col: number): Cursor => clampCursor(lines, { row, col });
	const first = (row: number): Cursor => at(row, vim.firstNonBlank(lines[row] ?? ""));
	switch (action) {
		case "half-page-down":
			return at(cur.row + half, cur.col);
		case "half-page-up":
			return at(cur.row - half, cur.col);
		case "page-down":
			return at(cur.row + page, cur.col);
		case "page-up":
			return at(cur.row - page, cur.col);
		case "screen-top":
			return first(screen.top);
		case "screen-middle":
			return first(screen.top + Math.floor((bottom - screen.top) / 2));
		case "screen-bottom":
			return first(bottom);
		default:
			break;
	}
	const motion = VIM_MOTIONS[action];
	if (motion === undefined) return null;
	const target = motion({ lines: lines as string[], row: cur.row, col: cur.col }, 1);
	return at(target.row, target.col);
}

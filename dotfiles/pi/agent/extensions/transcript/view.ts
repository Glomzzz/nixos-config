// The /transcript overlay: a read-only, scrollable view of the active branch.
import { matchesKey, truncateToWidth, wrapTextWithAnsi } from "@earendil-works/pi-tui";
import { parseKey } from "../modal-editor/keys";
import { actionFor, hasPrefix, type Keymap } from "../modal-editor/keymap";
import { applyMotion, clampCursor, type Cursor } from "./motions";

export interface Row {
	/** The row as drawn. It may carry ANSI styling from the Markdown renderer. */
	text: string;
	/** The row without styling. Motions and search read this. */
	plain: string;
	header: boolean;
}

/** Renders a message body to lines at "width". index.ts supplies the Markdown component. */
export type BodyRenderer = (text: string, width: number) => string[];

export interface Theme {
	fg(color: string, text: string): string;
}

export interface TuiLike {
	terminal: { rows: number };
	requestRender(): void;
}

/** The parts of a session entry this view reads. */
export interface SessionEntry {
	type: string;
	message?: { role?: string; content?: unknown; toolName?: string };
}

// Arrow and page keys the view takes on top of the motion keys.
const EXTRA_KEYS: Record<string, string> = {
	"<up>": "line-up",
	"<down>": "line-down",
	"<left>": "char-left",
	"<right>": "char-right",
	"<prior>": "page-up",
	"<next>": "page-down",
};

const HINT =
	"h/j/k/l w/b/e W/B/E 0/^/$ {/} gg/G H/M/L ^d/^u ^f/^b ^e/^y ^n/^p  SPC s s search  esc close";

// Splits text on SGR styling (ESC [ ... m). The separators land at odd indices.
const SGR = /(\x1b\[[0-9;]*m)/;

/** The text without SGR styling. */
export function stripAnsi(text: string): string {
	return text
		.split(SGR)
		.filter((_, i) => i % 2 === 0)
		.join("");
}

/** Reverse-video the visible character at "col". Past the end of the text, a space. */
export function highlightColumn(text: string, col: number): string {
	let out = "";
	let visible = 0;
	let placed = false;
	text.split(SGR).forEach((part, i) => {
		if (i % 2 === 1) {
			out += part;
			return;
		}
		for (let k = 0; k < part.length; k++) {
			const ch = part.charAt(k);
			if (!placed && visible === col) {
				out += "\x1b[7m" + ch + "\x1b[27m";
				placed = true;
			} else {
				out += ch;
			}
			visible++;
		}
	});
	return placed ? out : out + "\x1b[7m \x1b[27m";
}

function messageTexts(content: unknown): string[] {
	if (typeof content === "string") return [content];
	if (!Array.isArray(content)) return [];
	const out: string[] = [];
	for (const block of content) {
		if (!block || typeof block !== "object") continue;
		const b = block as { type?: string; text?: string; name?: string };
		if (b.type === "text" && typeof b.text === "string") out.push(b.text);
		else if (b.type === "toolCall") out.push("[tool call] " + (b.name ?? ""));
		else if (b.type === "image") out.push("[image]");
	}
	return out;
}

/** Body lines wrapped as plain text, used when there is no renderer. */
function plainLines(texts: string[], body: number): string[] {
	const out: string[] = [];
	for (const text of texts) {
		for (const line of text.split("\n")) out.push(...wrapTextWithAnsi(line, body));
	}
	return out;
}

function roleLabel(role: string | undefined, toolName: string | undefined): string {
	if (role === "user") return "you";
	if (role === "assistant") return "pi";
	if (role === "toolResult") return ("tool " + (toolName ?? "")).trim();
	return role ?? "message";
}

/**
 * Flatten message entries into display rows. Each body goes through "renderBody"
 * (Markdown) at the body width; without it the body is wrapped as plain text.
 */
export function transcriptRows(entries: SessionEntry[], width: number, renderBody?: BodyRenderer): Row[] {
	const rows: Row[] = [];
	const body = Math.max(10, width - 4);
	for (const entry of entries) {
		if (entry.type !== "message" || !entry.message) continue;
		const { role, content, toolName } = entry.message;
		const label = roleLabel(role, toolName);
		rows.push({ text: label, plain: label, header: true });
		const texts = messageTexts(content);
		const lines = renderBody ? renderBody(texts.join("\n\n"), body) : plainLines(texts, body);
		for (const line of lines) {
			const drawn = "  " + line;
			rows.push({ text: drawn, plain: stripAnsi(drawn), header: false });
		}
		rows.push({ text: "", plain: "", header: false });
	}
	return rows;
}

export class TranscriptView {
	private rows: Row[] = [];
	private lines: string[] = [];
	private cachedWidth = -1;
	private width = 80;
	private cur: Cursor = { row: 0, col: 0 };
	private top = 0;
	private pending = "";
	private gPending = false;
	private searching = false;
	private query = "";
	private matches: number[] = [];
	private matchIdx = -1;

	constructor(
		private readonly tui: TuiLike,
		private readonly theme: Theme,
		private readonly entries: SessionEntry[],
		private readonly close: () => void,
		private readonly keymap: Keymap,
		private readonly renderBody?: BodyRenderer,
	) {}

	/** The cursor position: row and column. */
	get position(): Cursor {
		return { row: this.cur.row, col: this.cur.col };
	}

	invalidate(): void {
		this.cachedWidth = -1;
	}

	/** Body rows: the terminal height minus the status and hint lines. */
	private bodyRows(): number {
		return Math.max(3, this.tui.terminal.rows - 2);
	}

	private ensureRows(width: number): void {
		this.width = width;
		if (this.cachedWidth === width) return;
		this.cachedWidth = width;
		this.rows = transcriptRows(this.entries, width, this.renderBody);
		this.lines = this.rows.map((row) => row.plain);
		this.cur = clampCursor(this.lines, this.cur);
		this.clamp();
	}

	private maxTop(): number {
		return Math.max(0, this.lines.length - this.bodyRows());
	}

	/** Keep the viewport inside the transcript, and the cursor row inside the viewport. */
	private clamp(): void {
		this.cur = clampCursor(this.lines, this.cur);
		this.top = Math.max(0, Math.min(this.top, this.maxTop()));
		const body = this.bodyRows();
		if (this.cur.row < this.top) this.top = this.cur.row;
		if (this.cur.row >= this.top + body) this.top = this.cur.row - body + 1;
		this.top = Math.max(0, Math.min(this.top, this.maxTop()));
	}

	private jumpTo(row: number): void {
		this.cur = { row, col: 0 };
		this.clamp();
	}

	private scroll(delta: number): void {
		this.top = Math.max(0, Math.min(this.top + delta, this.maxTop()));
		const body = this.bodyRows();
		if (this.cur.row < this.top) this.cur = { row: this.top, col: this.cur.col };
		if (this.cur.row >= this.top + body) this.cur = { row: this.top + body - 1, col: this.cur.col };
		this.clamp();
	}

	/** Run a motion action from the shared key list. */
	private runMotion(action: string): void {
		if (action === "line-scroll-down") {
			this.scroll(1);
			return;
		}
		if (action === "line-scroll-up") {
			this.scroll(-1);
			return;
		}
		const next = applyMotion(action, this.lines, this.cur, { top: this.top, body: this.bodyRows() });
		if (next !== null) this.cur = next;
		this.clamp();
	}

	private startSearch(): void {
		this.searching = true;
		this.query = "";
		this.matches = [];
		this.matchIdx = -1;
	}

	private clearSearch(): void {
		this.searching = false;
		this.query = "";
		this.matches = [];
		this.matchIdx = -1;
	}

	private runSearch(): void {
		const needle = this.query.toLowerCase();
		this.matches = needle
			? this.rows.flatMap((row, index) => (row.plain.toLowerCase().includes(needle) ? [index] : []))
			: [];
		const next = this.matches.findIndex((index) => index >= this.cur.row);
		this.matchIdx = this.matches.length === 0 ? -1 : next >= 0 ? next : 0;
		if (this.matchIdx >= 0) this.jumpTo(this.matches[this.matchIdx]!);
	}

	/** Step to the next or previous match; without a search, move by line. */
	private step(forward: boolean): void {
		if (this.matches.length === 0) {
			this.runMotion(forward ? "line-down" : "line-up");
			return;
		}
		const count = this.matches.length;
		this.matchIdx = (this.matchIdx + (forward ? 1 : count - 1)) % count;
		this.jumpTo(this.matches[this.matchIdx]!);
	}

	private handleSearchInput(data: string): void {
		if (matchesKey(data, "escape")) {
			this.clearSearch();
		} else if (matchesKey(data, "enter")) {
			this.searching = false;
			this.runSearch();
		} else if (matchesKey(data, "backspace")) {
			this.query = this.query.slice(0, -1);
		} else if (data.length === 1 && data >= " " && data !== "\x7f") {
			this.query += data;
		}
	}

	private handleKey(data: string): void {
		if (matchesKey(data, "escape")) {
			this.pending = "";
			this.gPending = false;
			if (this.query || this.matches.length > 0) this.clearSearch();
			else this.close();
			return;
		}
		// SPC s s starts a search.
		if (this.pending === " ") {
			this.pending = data === "s" ? " s" : "";
			return;
		}
		if (this.pending === " s") {
			this.pending = "";
			if (data === "s") this.startSearch();
			return;
		}
		if (data === " ") {
			this.pending = " ";
			return;
		}

		const key = parseKey(data);
		if (key === null) return;
		// C-n and C-p step matches while a search is kept, and move by line otherwise.
		if (key === "C-n") {
			this.step(true);
			return;
		}
		if (key === "C-p") {
			this.step(false);
			return;
		}
		if (this.gPending) {
			this.gPending = false;
			const action = actionFor(this.keymap, "motion", "g" + key);
			if (action !== undefined) this.runMotion(action);
			return;
		}
		if (key === "g" && hasPrefix(this.keymap, "motion", "g")) {
			this.gPending = true;
			return;
		}
		const action = actionFor(this.keymap, "motion", key) ?? EXTRA_KEYS[key];
		if (action !== undefined) this.runMotion(action);
	}

	handleInput(data: string): void {
		this.ensureRows(this.width);
		if (this.searching) this.handleSearchInput(data);
		else this.handleKey(data);
		this.tui.requestRender();
	}

	render(width: number): string[] {
		this.ensureRows(width);
		this.clamp();
		const body = this.bodyRows();
		const out: string[] = [];
		for (let i = this.top; i < this.top + body; i++) {
			const row = this.rows[i];
			if (!row) {
				out.push("");
				continue;
			}
			const current = i === this.cur.row;
			const mark = current ? this.theme.fg("accent", "> ") : "  ";
			const text = current
				? highlightColumn(row.text, this.cur.col)
				: row.header
					? this.theme.fg("accent", row.text)
					: row.text;
			out.push(truncateToWidth(mark + text, width));
		}

		const shown = this.rows.length === 0 ? 0 : this.cur.row + 1;
		let status = "transcript " + shown + "/" + this.rows.length + "  col " + (this.cur.col + 1);
		if (this.query) {
			status += "  /" + this.query + " " + (this.matches.length ? this.matchIdx + 1 : 0) + "/" + this.matches.length;
		}
		if (this.searching) status += "  search: " + this.query + "_";
		out.push(truncateToWidth(this.theme.fg("accent", status), width));
		out.push(truncateToWidth(this.theme.fg("dim", HINT), width));
		return out;
	}
}

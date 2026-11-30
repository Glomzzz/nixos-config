/**
 * /transcript: a read-only view of the active branch with Vim scroll keys.
 *
 * Opens as an overlay in both regular and fullscreen layouts.  Prompt editing
 * is untouched: the overlay only captures keys while it is open.
 *
 * Keys in the view:
 *   j / k             move the cursor one line
 *   gg / G            first / last line
 *   ctrl+d / ctrl+u   half page down / up
 *   ctrl+f / ctrl+b   page down / up
 *   ctrl+e / ctrl+y   scroll one line, keeping the cursor visible
 *   SPC s s           start search; type the query, Enter keeps the matches
 *   ctrl+n / ctrl+p   next / previous match (line motion without a search)
 *   Esc               cancel search input, clear an active search, or close
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { matchesKey, truncateToWidth, wrapTextWithAnsi } from "@earendil-works/pi-tui";

interface Row {
	text: string;
	header: boolean;
}

interface Theme {
	fg(color: string, text: string): string;
}

interface TuiLike {
	terminal: { rows: number };
	requestRender(): void;
}

/** The parts of a session entry this view reads. */
interface SessionEntry {
	type: string;
	message?: { role?: string; content?: unknown; toolName?: string };
}

const HINT =
	"j/k line  gg/G ends  ^d/^u half  ^f/^b page  ^e/^y scroll  SPC s s search  ^n/^p match  esc close";

function messageTexts(content: unknown): string[] {
	if (typeof content === "string") return [content];
	if (!Array.isArray(content)) return [];
	const out: string[] = [];
	for (const block of content) {
		if (!block || typeof block !== "object") continue;
		const b = block as { type?: string; text?: string; name?: string };
		if (b.type === "text" && typeof b.text === "string") out.push(b.text);
		else if (b.type === "toolCall") out.push(`[tool call] ${b.name ?? ""}`);
		else if (b.type === "image") out.push("[image]");
	}
	return out;
}

/** Flatten message entries into display rows wrapped to `width`. */
export function transcriptRows(entries: SessionEntry[], width: number): Row[] {
	const rows: Row[] = [];
	const body = Math.max(10, width - 2);
	for (const entry of entries) {
		if (entry.type !== "message" || !entry.message) continue;
		const { role, content, toolName } = entry.message;
		const label =
			role === "user" ? "you" : role === "assistant" ? "pi" : role === "toolResult" ? `tool ${toolName ?? ""}`.trim() : (role ?? "message");
		rows.push({ text: label, header: true });
		for (const text of messageTexts(content)) {
			for (const line of text.split("\n")) {
				for (const wrapped of wrapTextWithAnsi(line, body)) rows.push({ text: `  ${wrapped}`, header: false });
			}
		}
		rows.push({ text: "", header: false });
	}
	return rows;
}

export class TranscriptView {
	private rows: Row[] = [];
	private cachedWidth = -1;
	private cur = 0;
	private top = 0;
	private pending = "";
	private searching = false;
	private query = "";
	private matches: number[] = [];
	private matchIdx = -1;

	constructor(
		private readonly tui: TuiLike,
		private readonly theme: Theme,
		private readonly entries: SessionEntry[],
		private readonly close: () => void,
	) {}

	invalidate(): void {
		this.cachedWidth = -1;
	}

	/** Body rows: the terminal height minus the status and hint lines. */
	private bodyRows(): number {
		return Math.max(3, this.tui.terminal.rows - 2);
	}

	private ensureRows(width: number): void {
		if (this.cachedWidth === width) return;
		this.cachedWidth = width;
		this.rows = transcriptRows(this.entries, width);
		this.cur = Math.min(this.cur, Math.max(0, this.rows.length - 1));
		this.clamp();
	}

	private maxTop(): number {
		return Math.max(0, this.rows.length - this.bodyRows());
	}

	/** Keep the viewport inside the transcript and the cursor inside the viewport. */
	private clamp(): void {
		this.cur = Math.max(0, Math.min(this.cur, Math.max(0, this.rows.length - 1)));
		this.top = Math.max(0, Math.min(this.top, this.maxTop()));
		const body = this.bodyRows();
		if (this.cur < this.top) this.top = this.cur;
		if (this.cur >= this.top + body) this.top = this.cur - body + 1;
		this.top = Math.max(0, Math.min(this.top, this.maxTop()));
	}

	private moveCursor(delta: number): void {
		this.cur += delta;
		this.clamp();
	}

	private jumpTo(index: number): void {
		this.cur = index;
		this.clamp();
	}

	private scroll(delta: number): void {
		this.top = Math.max(0, Math.min(this.top + delta, this.maxTop()));
		const body = this.bodyRows();
		if (this.cur < this.top) this.cur = this.top;
		if (this.cur >= this.top + body) this.cur = this.top + body - 1;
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
			? this.rows.flatMap((row, index) => (row.text.toLowerCase().includes(needle) ? [index] : []))
			: [];
		const next = this.matches.findIndex((index) => index >= this.cur);
		this.matchIdx = this.matches.length === 0 ? -1 : next >= 0 ? next : 0;
		if (this.matchIdx >= 0) this.jumpTo(this.matches[this.matchIdx]);
	}

	/** Step to the next or previous match; without a search, move by line. */
	private step(forward: boolean): void {
		if (this.matches.length === 0) {
			this.moveCursor(forward ? 1 : -1);
			return;
		}
		const count = this.matches.length;
		this.matchIdx = (this.matchIdx + (forward ? 1 : count - 1)) % count;
		this.jumpTo(this.matches[this.matchIdx]);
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

	handleInput(data: string): void {
		if (this.searching) {
			this.handleSearchInput(data);
			this.tui.requestRender();
			return;
		}
		const body = this.bodyRows();
		const half = Math.max(1, Math.floor(body / 2));
		const page = Math.max(1, body - 1);

		// Sequences: SPC s s and gg.
		if (this.pending === " ") {
			this.pending = data === "s" ? " s" : "";
			this.tui.requestRender();
			return;
		}
		if (this.pending === " s") {
			this.pending = "";
			if (data === "s") this.startSearch();
			this.tui.requestRender();
			return;
		}
		if (this.pending === "g") {
			this.pending = "";
			if (data === "g") this.jumpTo(0);
			this.tui.requestRender();
			return;
		}

		if (matchesKey(data, "escape")) {
			if (this.query || this.matches.length > 0) this.clearSearch();
			else this.close();
		} else if (data === " ") this.pending = " ";
		else if (data === "g") this.pending = "g";
		else if (data === "G") this.jumpTo(this.rows.length - 1);
		else if (data === "j" || matchesKey(data, "down")) this.moveCursor(1);
		else if (data === "k" || matchesKey(data, "up")) this.moveCursor(-1);
		else if (matchesKey(data, "ctrl+d")) this.moveCursor(half);
		else if (matchesKey(data, "ctrl+u")) this.moveCursor(-half);
		else if (matchesKey(data, "ctrl+f")) this.moveCursor(page);
		else if (matchesKey(data, "ctrl+b")) this.moveCursor(-page);
		else if (matchesKey(data, "ctrl+e")) this.scroll(1);
		else if (matchesKey(data, "ctrl+y")) this.scroll(-1);
		else if (matchesKey(data, "ctrl+n")) this.step(true);
		else if (matchesKey(data, "ctrl+p")) this.step(false);
		else return;

		this.tui.requestRender();
	}

	render(width: number): string[] {
		this.ensureRows(width);
		this.clamp();
		const body = this.bodyRows();
		const lines: string[] = [];
		for (let i = this.top; i < this.top + body; i++) {
			const row = this.rows[i];
			if (!row) {
				lines.push("");
				continue;
			}
			const mark = i === this.cur ? this.theme.fg("accent", "> ") : "  ";
			const text = row.header ? this.theme.fg("accent", row.text) : row.text;
			lines.push(truncateToWidth(mark + text, width));
		}

		let status = `transcript ${Math.min(this.cur + 1, this.rows.length)}/${this.rows.length}`;
		if (this.query) {
			status += `  /${this.query} ${this.matches.length ? this.matchIdx + 1 : 0}/${this.matches.length}`;
		}
		if (this.searching) status += `  search: ${this.query}_`;
		lines.push(truncateToWidth(this.theme.fg("accent", status), width));
		lines.push(truncateToWidth(this.theme.fg("dim", HINT), width));
		return lines;
	}
}

export default function (pi: ExtensionAPI) {
	pi.registerCommand("transcript", {
		description: "Read the active transcript with Vim scroll keys",
		handler: async (_args, ctx) => {
			if (ctx.mode !== "tui") {
				ctx.ui.notify("transcript needs the interactive TUI", "error");
				return;
			}
			const entries = ctx.sessionManager.getBranch() as unknown as SessionEntry[];
			await ctx.ui.custom<void>(
				(tui, theme, _keybindings, done) =>
					new TranscriptView(tui as unknown as TuiLike, theme as unknown as Theme, entries, () => done()),
				{
					overlay: true,
					overlayOptions: { anchor: "top-left", width: "100%", maxHeight: "100%" },
				},
			);
		},
	});
}

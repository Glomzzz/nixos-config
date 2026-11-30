import { describe, expect, mock, test } from "bun:test";

// pi-tui is not resolvable from this directory.  The view uses three of its helpers,
// so give it simple versions.
const SEQUENCES: Record<string, string[]> = { escape: ["\x1b"], enter: ["\r"], backspace: ["\x7f"] };
mock.module("@earendil-works/pi-tui", () => ({
	matchesKey: (data: string, key: string) => (SEQUENCES[key] ?? []).includes(data),
	truncateToWidth: (text: string, width: number) => text.slice(0, width),
	wrapTextWithAnsi: (line: string, width: number) => {
		const out: string[] = [];
		for (let i = 0; i < line.length; i += width) out.push(line.slice(i, i + width));
		return out.length > 0 ? out : [""];
	},
}));

const { TranscriptView, transcriptRows } = await import("../view");
const { DEFAULTS } = await import("../../modal-editor/defaults");
const { buildKeymap } = await import("../../modal-editor/keymap");

const entries = [
	{ type: "message", message: { role: "user", content: "alpha beta\ngamma" } },
	{ type: "message", message: { role: "assistant", content: [{ type: "text", text: "delta epsilon" }] } },
];

function open(state: { closed: boolean }) {
	const tui = { terminal: { rows: 30 }, requestRender() {} };
	const theme = { fg: (_color: string, text: string) => text };
	const view = new TranscriptView(tui, theme, entries, () => {
		state.closed = true;
	}, buildKeymap(DEFAULTS));
	view.render(80);
	return view;
}

function press(view: { handleInput(data: string): void }, keys: string): void {
	for (const ch of keys) view.handleInput(ch);
}

describe("transcriptRows", () => {
	test("headers, wrapped body lines, and a blank row after each message", () => {
		const rows = transcriptRows(entries, 80);
		expect(rows.map((row) => row.text)).toEqual(["you", "  alpha beta", "  gamma", "", "pi", "  delta epsilon", ""]);
		expect(rows[0]!.header).toBe(true);
		expect(rows[1]!.header).toBe(false);
	});
});

describe("TranscriptView motions", () => {
	test("starts at the top row, column 0", () => {
		const view = open({ closed: false });
		expect(view.position).toEqual({ row: 0, col: 0 });
	});

	test("j moves down a row; w and w move across words", () => {
		const view = open({ closed: false });
		press(view, "jww");
		expect(view.position).toEqual({ row: 1, col: 8 });
	});

	test("0, dollar, and caret move within the row", () => {
		const view = open({ closed: false });
		press(view, "j$");
		expect(view.position).toEqual({ row: 1, col: 11 });
		press(view, "0");
		expect(view.position).toEqual({ row: 1, col: 0 });
		press(view, "^");
		expect(view.position).toEqual({ row: 1, col: 2 });
	});

	test("e and b move to word ends and starts", () => {
		const view = open({ closed: false });
		press(view, "je");
		expect(view.position).toEqual({ row: 1, col: 6 });
		press(view, "b");
		expect(view.position).toEqual({ row: 1, col: 2 });
	});

	test("G and gg go to the last and first rows", () => {
		const view = open({ closed: false });
		press(view, "G");
		expect(view.position.row).toBe(6);
		press(view, "gg");
		expect(view.position.row).toBe(0);
	});

	test("braces move between blank rows", () => {
		const view = open({ closed: false });
		press(view, "}");
		expect(view.position.row).toBe(3);
	});

	test("H, M, and L use the rows on screen", () => {
		const view = open({ closed: false });
		press(view, "L");
		expect(view.position.row).toBe(6);
		press(view, "H");
		expect(view.position.row).toBe(0);
		press(view, "M");
		expect(view.position.row).toBe(3);
	});

	test("C-n and C-p move by line when no search is kept", () => {
		const view = open({ closed: false });
		press(view, "\x0e");
		expect(view.position.row).toBe(1);
		press(view, "\x10");
		expect(view.position.row).toBe(0);
	});
});

describe("TranscriptView search and escape", () => {
	test("SPC s s, a query, and Enter jump to the first match", () => {
		const view = open({ closed: false });
		press(view, " ss");
		press(view, "delta");
		view.handleInput("\r");
		expect(view.position.row).toBe(5);
	});

	test("Escape clears a search, then closes the view", () => {
		const state = { closed: false };
		const view = open(state);
		press(view, " ss");
		press(view, "gamma");
		view.handleInput("\r");
		view.handleInput("\x1b");
		expect(state.closed).toBe(false);
		view.handleInput("\x1b");
		expect(state.closed).toBe(true);
	});

	test("Escape closes the view when nothing is open", () => {
		const state = { closed: false };
		open(state).handleInput("\x1b");
		expect(state.closed).toBe(true);
	});
});

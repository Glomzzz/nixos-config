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

const { TranscriptView, transcriptRows, highlightColumn, stripAnsi } = await import("../view");
const { buildViewKeymap } = await import("../keymap");

test("the reverse-video cursor keeps a supplementary Han grapheme whole", () => {
	expect(highlightColumn("中文𠮷︀", 2)).toBe("中文\x1b[7m𠮷︀\x1b[27m");
});

const entries = [
	{ type: "message", message: { role: "user", content: "alpha beta\ngamma" } },
	{ type: "message", message: { role: "assistant", content: [{ type: "text", text: "delta epsilon" }] } },
];

function open(state: { closed: boolean }, renderBody?: (text: string, width: number) => string[]) {
	const tui = { terminal: { rows: 30 }, requestRender() {} };
	const theme = { fg: (_color: string, text: string) => text };
	const view = new TranscriptView(
		tui,
		theme,
		entries,
		() => {
			state.closed = true;
		},
		buildViewKeymap(),
		renderBody,
	);
	view.render(80);
	return view;
}

// Each argument is one key, as the terminal sends it.
function press(view: { handleInput(data: string): void }, ...keys: string[]): void {
	for (const key of keys) view.handleInput(key);
}

// Plain text, one character at a time.
function typed(view: { handleInput(data: string): void }, text: string): void {
	for (const ch of text) view.handleInput(ch);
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
		expect(open({ closed: false }).position).toEqual({ row: 0, col: 0 });
	});

	test("M-j and M-k move a row; M-L and M-H move by word", () => {
		const view = open({ closed: false });
		press(view, "\x1bj", "\x1bL", "\x1bL");
		expect(view.position).toEqual({ row: 1, col: 8 });
		press(view, "\x1bH");
		expect(view.position).toEqual({ row: 1, col: 2 });
		press(view, "\x1bk");
		expect(view.position).toEqual({ row: 0, col: 2 });
	});

	test("M-O and M-Y move within the row", () => {
		const view = open({ closed: false });
		press(view, "\x1bj", "\x1bO");
		expect(view.position).toEqual({ row: 1, col: 11 });
		press(view, "\x1bY");
		expect(view.position).toEqual({ row: 1, col: 0 });
	});

	test("M-U and M-I go to the last and first rows", () => {
		const view = open({ closed: false });
		press(view, "\x1bU");
		expect(view.position).toEqual({ row: 6, col: 0 });
		press(view, "\x1bI");
		expect(view.position).toEqual({ row: 0, col: 0 });
	});

	test("M-J and M-K move by paragraph", () => {
		const view = open({ closed: false });
		press(view, "\x1bJ");
		expect(view.position.row).toBe(3);
		press(view, "\x1bK");
		expect(view.position.row).toBe(0);
	});

	test("the arrow keys move like M-h to M-l", () => {
		const view = open({ closed: false });
		press(view, "\x1b[B", "\x1b[C");
		expect(view.position).toEqual({ row: 1, col: 1 });
	});

	test("C-n and C-p do nothing without a search", () => {
		const view = open({ closed: false });
		press(view, "\x0e");
		expect(view.position.row).toBe(0);
	});
});

describe("TranscriptView search and escape", () => {
	test("C-f, a query, and Enter jump to the first match", () => {
		const view = open({ closed: false });
		press(view, "\x06");
		typed(view, "delta");
		press(view, "\r");
		expect(view.position.row).toBe(5);
	});

	test("C-n and C-p step through the matches of a kept search", () => {
		const view = open({ closed: false });
		press(view, "\x06");
		typed(view, "a");
		press(view, "\r");
		expect(view.position.row).toBe(1);
		press(view, "\x0e");
		expect(view.position.row).toBe(2);
		press(view, "\x10");
		expect(view.position.row).toBe(1);
	});

	test("Escape clears a search, then closes the view", () => {
		const state = { closed: false };
		const view = open(state);
		press(view, "\x06");
		typed(view, "gamma");
		press(view, "\r");
		press(view, "\x1b");
		expect(state.closed).toBe(false);
		press(view, "\x1b");
		expect(state.closed).toBe(true);
	});

	test("C-j and C-q close the view", () => {
		for (const key of ["\n", "\x11"]) {
			const state = { closed: false };
			press(open(state), key);
			expect(state.closed).toBe(true);
		}
	});

	test("M-u pages down", () => {
		const view = open({ closed: false });
		press(view, "\x1bu");
		expect(view.position.row).toBeGreaterThan(0);
	});

	test("Escape closes the view when nothing is open", () => {
		const state = { closed: false };
		press(open(state), "\x1b");
		expect(state.closed).toBe(true);
	});
});

// Markdown bodies: the renderer is injected, so these tests use a stand-in for pi's Markdown.
describe("Markdown bodies", () => {
	const widths: number[] = [];
	// A stand-in for the Markdown component: a bold first line, then a plain line.
	const styled = (text: string, width: number): string[] => {
		widths.push(width);
		return ["\x1b[1m" + (text.split("\n")[0] ?? "") + "\x1b[22m", "second line"];
	};

	test("bodies render at the body width and keep their styling in the drawn text", () => {
		widths.length = 0;
		const rows = transcriptRows(entries, 80, styled);
		expect(widths).toEqual([76, 76]);
		expect(rows[0]).toEqual({ text: "you", plain: "you", header: true });
		expect(rows[1]!.text).toBe("  \x1b[1malpha beta\x1b[22m");
		expect(rows[1]!.plain).toBe("  alpha beta");
		expect(rows[2]!.plain).toBe("  second line");
	});

	test("search matches the text without its styling", () => {
		const split = (_text: string): string[] => ["del\x1b[1mta epsilon"];
		const view = open({ closed: false }, split);
		press(view, "\x06");
		typed(view, "delta");
		press(view, "\r");
		expect(view.position.row).toBe(1);
	});

	test("the cursor row keeps its styling while the cursor is drawn", () => {
		const view = open({ closed: false }, styled);
		press(view, "\x1bj");
		const lines = view.render(80);
		const cursorLine = lines.find((line) => line.includes("\x1b[7m"));
		expect(cursorLine).toBeDefined();
		expect(cursorLine).toContain("\x1b[1m");
	});

	test("highlightColumn and stripAnsi work on visible columns", () => {
		expect(highlightColumn("\x1b[1mab\x1b[22mc", 1)).toBe("\x1b[1ma\x1b[7mb\x1b[27m\x1b[22mc");
		expect(highlightColumn("ab", 5)).toBe("ab\x1b[7m \x1b[27m");
		expect(stripAnsi("\x1b[1mhi\x1b[22m there")).toBe("hi there");
	});
});

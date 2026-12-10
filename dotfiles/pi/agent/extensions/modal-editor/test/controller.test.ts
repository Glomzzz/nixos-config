import { describe, expect, test } from "bun:test";
import { DEFAULTS } from "../defaults";
import { ModalController, type Outcome, walkCursor } from "../controller";
import { buildKeymap } from "../keymap";
import { parseKey } from "../keys";
import type { View } from "../motion";
import type { Pos } from "../selection";

const keymap = buildKeymap(DEFAULTS);
const v = (lines: string[], row = 0, col = 0): View => ({ lines, row, col });
const press = (data: string, view: View, anchor: Pos | null = null): Outcome =>
	new ModalController(() => keymap).handle(parseKey(data), view, anchor);
const moved = (view: View, anchor: Pos | null = null): Outcome => ({ kind: "view", view, anchor });

describe("motion keys (decisions 0017-0019)", () => {
	test("M-h and M-l move one character", () => {
		expect(press("\x1bh", v(["abc"], 0, 2))).toEqual(moved(v(["abc"], 0, 1)));
		expect(press("\x1bl", v(["abc"], 0, 1))).toEqual(moved(v(["abc"], 0, 2)));
	});

	test("M-j and M-k move one line and keep the column", () => {
		expect(press("\x1bj", v(["a", "bc"], 0, 1))).toEqual(moved(v(["a", "bc"], 1, 1)));
		expect(press("\x1bk", v(["a", "bc"], 1, 1))).toEqual(moved(v(["a", "bc"], 0, 1)));
	});

	test("M-y and M-o move by word (decision 0031)", () => {
		expect(press("\x1bo", v(["ab cd"], 0, 0))).toEqual(moved(v(["ab cd"], 0, 3)));
		expect(press("\x1by", v(["ab cd"], 0, 3))).toEqual(moved(v(["ab cd"], 0, 0)));
	});

	test("M-J and M-K move by paragraph", () => {
		expect(press("\x1bJ", v(["a", "", "b"]))).toEqual(moved(v(["a", "", "b"], 1, 0)));
		expect(press("\x1bK", v(["a", "", "b"], 2, 0))).toEqual(moved(v(["a", "", "b"], 1, 0)));
	});

	test("M-H and M-L go to the indent and the end before trailing blanks; Shift does not select; M-Y and M-O to the true ends", () => {
		expect(press("\x1b[104;4u", v(["  ab  "], 0, 4))).toEqual(moved(v(["  ab  "], 0, 2)));
		expect(press("\x1bL", v(["  ab  "], 0, 0))).toEqual(moved(v(["  ab  "], 0, 4)));
		expect(press("\x1bY", v(["  ab  "], 0, 4))).toEqual(moved(v(["  ab  "], 0, 0)));
		expect(press("\x1bO", v(["  ab  "], 0, 0))).toEqual(moved(v(["  ab  "], 0, 6)));
	});

	test("M-I and M-U go to the start and end of the text", () => {
		expect(press("\x1bI", v(["ab", "cd"], 1, 1))).toEqual(moved(v(["ab", "cd"], 0, 0)));
		expect(press("\x1bU", v(["ab", "cd"], 0, 0))).toEqual(moved(v(["ab", "cd"], 1, 2)));
	});

	test("M-i and M-u send pi's page keys", () => {
		expect(press("\x1bi", v(["x"]))).toEqual({ kind: "keys", data: ["\x1b[5~"] });
		expect(press("\x1bu", v(["x"]))).toEqual({ kind: "keys", data: ["\x1b[6~"] });
	});

	test("motions never change the text", () => {
		const outcome = press("\x1bl", v(["abc"], 0, 1));
		expect(outcome.kind === "view" ? outcome.view.lines : null).toEqual(["abc"]);
	});
});

describe("selection (decisions 0011, 0020)", () => {
	test("M-SPC sets the anchor at the cursor, and again drops it", () => {
		expect(press("\x1b ", v(["abc"], 0, 1))).toEqual(moved(v(["abc"], 0, 1), { row: 0, col: 1 }));
		expect(press("\x1b ", v(["abc"], 0, 2), { row: 0, col: 1 })).toEqual({ kind: "deselect" });
	});

	test("with an anchor, a plain motion extends the selection", () => {
		expect(press("\x1bl", v(["abc"], 0, 1), { row: 0, col: 0 })).toEqual(moved(v(["abc"], 0, 2), { row: 0, col: 0 }));
	});

	test("the Shift arrows of keyd's selection layer select", () => {
		expect(press("\x1b[1;2D", v(["abc"], 0, 2))).toEqual(moved(v(["abc"], 0, 1), { row: 0, col: 2 }));
		expect(press("\x1b[1;6C", v(["ab cd"], 0, 0))).toEqual(moved(v(["ab cd"], 0, 3), { row: 0, col: 0 }));
		expect(press("\x1b[1;2D", v(["abc"], 0, 1), { row: 0, col: 2 })).toEqual(moved(v(["abc"], 0, 0), { row: 0, col: 2 }));
	});

	test("M-6 selects the line, M-7 the paragraph, C-a everything", () => {
		const lines = ["a", "bc", "", "d"];
		expect(press("\x1b6", v(lines, 1, 1))).toEqual(moved(v(lines, 1, 2), { row: 1, col: 0 }));
		expect(press("\x1b7", v(lines, 1, 1))).toEqual(moved(v(lines, 1, 2), { row: 0, col: 0 }));
		expect(press("\x01", v(lines, 1, 1))).toEqual(moved(v(lines, 3, 1), { row: 0, col: 0 }));
	});

	test("Escape ends a selection instead of reaching pi", () => {
		expect(press("\x1b", v(["abc"], 0, 2), { row: 0, col: 0 })).toEqual({ kind: "deselect" });
		expect(press("\x1b", v(["abc"], 0, 2))).toEqual({ kind: "send" });
	});
});

describe("deletion (decisions 0021, 0031)", () => {
	test("each deletion chord sends pi's own deletion key", () => {
		expect(press("\x1bd", v(["abc"], 0, 2))).toEqual({ kind: "keys", data: ["\x7f"] });
		expect(press("\x1bf", v(["abc"], 0, 2))).toEqual({ kind: "keys", data: ["\x1b[3~"] });
		expect(press("\x1be", v(["abc"], 0, 2))).toEqual({ kind: "keys", data: ["\x1b\x7f"] });
		expect(press("\x1br", v(["abc"], 0, 2))).toEqual({ kind: "keys", data: ["\x1b[3;3~"] });
		expect(press("\x1bD", v(["abc"], 0, 2))).toEqual({ kind: "keys", data: ["\x15"] });
		expect(press("\x1bF", v(["abc"], 0, 2))).toEqual({ kind: "keys", data: ["\x0b"] });
	});

	test("M-g deletes the line with its line break", () => {
		expect(press("\x1bg", v(["a", "b"], 0, 0))).toEqual({ kind: "keys", data: ["\x1b[H", "\x0b", "\x1b[3~"] });
		expect(press("\x1bg", v(["a", "b"], 1, 0))).toEqual({ kind: "keys", data: ["\x1b[H", "\x0b", "\x7f"] });
	});

	test("with a selection, a deletion chord removes it", () => {
		expect(press("\x1bd", v(["abc"], 0, 2), { row: 0, col: 0 })).toEqual({ kind: "remove" });
	});
});

describe("clipboard and clear (decisions 0022, 0027)", () => {
	const anchor = { row: 0, col: 0 };

	test("C-g ends a selection and keeps the text", () => {
		expect(press("\x07", v(["abc"], 0, 2), anchor)).toEqual({ kind: "deselect" });
	});

	test("C-g clears the text when nothing is selected", () => {
		expect(press("\x07", v(["abc"], 0, 2))).toEqual({ kind: "clear" });
	});

	test("C-c copies and C-x cuts a selection", () => {
		expect(press("\x03", v(["abc"], 0, 2), anchor)).toEqual({ kind: "copy" });
		expect(press("\x18", v(["abc"], 0, 2), anchor)).toEqual({ kind: "cut" });
	});

	test("without a selection, C-c copies the line and C-x cuts it", () => {
		expect(press("\x03", v(["abc"], 0, 2))).toEqual({ kind: "copy-line" });
		expect(press("\x18", v(["abc"], 0, 2))).toEqual({ kind: "cut-line", data: ["\x1b[H", "\x0b"] });
	});
});

describe("keys that go to pi, and keys that do nothing", () => {
	test("text, Enter, paste, undo, and keys outside the standard go to pi", () => {
		for (const key of ["a", "\r", "\x16", "\x1a", "\x7f", "\x0f"]) {
			expect(press(key, v(["x"]))).toEqual({ kind: "send" });
		}
	});

	test("C-l goes to pi, where the transcript extension opens the viewer", () => {
		expect(press("\x0c", v(["x"]))).toEqual({ kind: "send" });
	});

	test("standard chords pi has no action for do nothing", () => {
		for (const key of ["\x08", "\x0b", "\x14", "\x1bp", "\x1b9", "\x1b.", "\x06"]) {
			expect(press(key, v(["x"]))).toEqual({ kind: "none" });
		}
	});

	test("M-a opens pi's command list on an empty prompt", () => {
		expect(press("\x1ba", v([""]))).toEqual({ kind: "keys", data: ["/"] });
		expect(press("\x1ba", v(["x"]))).toEqual({ kind: "none" });
	});
});

describe("walkCursor", () => {
	// A base editor that moves one character or one line per arrow key, as pi's editor does.
	function fake(lines: string[], row: number, col: number) {
		const state = { row, col };
		const walker = {
			cursor: () => ({ line: state.row, col: state.col }),
			arrow: (key: "up" | "down" | "left" | "right") => {
				if (key === "left" && state.col > 0) state.col--;
				if (key === "right" && state.col < (lines[state.row] ?? "").length) state.col++;
				if (key === "up" && state.row > 0) {
					state.row--;
					state.col = Math.min(state.col, (lines[state.row] ?? "").length);
				}
				if (key === "down" && state.row < lines.length - 1) {
					state.row++;
					state.col = Math.min(state.col, (lines[state.row] ?? "").length);
				}
			},
		};
		return { state, walker };
	}

	test("reaches a column in the middle of a long line", () => {
		const lines = ["x".repeat(200)];
		const editor = fake(lines, 0, 199);
		walkCursor(editor.walker, lines, 0, 100);
		expect(editor.state).toEqual({ row: 0, col: 100 });
	});

	test("walks up and down several lines, then along", () => {
		const lines = ["short", "a much longer line of text", "", "mid line"];
		const editor = fake(lines, 3, 7);
		walkCursor(editor.walker, lines, 0, 3);
		expect(editor.state).toEqual({ row: 0, col: 3 });
		walkCursor(editor.walker, lines, 1, 20);
		expect(editor.state).toEqual({ row: 1, col: 20 });
	});

	test("a key that does not move the cursor ends the walk", () => {
		let presses = 0;
		const walker = { cursor: () => ({ line: 0, col: 0 }), arrow: () => presses++ };
		walkCursor(walker, ["abc", "def"], 1, 2);
		expect(presses).toBe(2);
	});
});

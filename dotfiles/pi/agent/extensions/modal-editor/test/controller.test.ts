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

describe("shared motion keys", () => {
	test("C-h and C-l move one character", () => {
		expect(press("\x08", v(["abc"], 0, 2))).toEqual(moved(v(["abc"], 0, 1)));
		expect(press("\x0c", v(["abc"], 0, 1))).toEqual(moved(v(["abc"], 0, 2)));
	});

	test("C-j and C-k move one line and keep the column", () => {
		expect(press("\x0a", v(["a", "bc"], 0, 1))).toEqual(moved(v(["a", "bc"], 1, 1)));
		expect(press("\x0b", v(["a", "bc"], 1, 1))).toEqual(moved(v(["a", "bc"], 0, 1)));
	});

	test("M-h and M-l move by word", () => {
		expect(press("\x1bl", v(["ab cd"], 0, 0))).toEqual(moved(v(["ab cd"], 0, 3)));
		expect(press("\x1bh", v(["ab cd"], 0, 3))).toEqual(moved(v(["ab cd"], 0, 0)));
	});

	test("M-j and M-k move by paragraph", () => {
		expect(press("\x1bj", v(["a", "", "b"]))).toEqual(moved(v(["a", "", "b"], 1, 0)));
		expect(press("\x1bk", v(["a", "", "b"], 2, 0))).toEqual(moved(v(["a", "", "b"], 1, 0)));
	});

	test("C-M-h goes to the line start, and C-M-l past the last character", () => {
		expect(press("\x1b[104;7u", v(["abc"], 0, 2))).toEqual(moved(v(["abc"], 0, 0)));
		expect(press("\x1b[108;7u", v(["abc"], 0, 1))).toEqual(moved(v(["abc"], 0, 3)));
	});

	test("C-M-k and C-M-j go to the start and end of the text", () => {
		expect(press("\x1b[107;7u", v(["ab", "cd"], 1, 1))).toEqual(moved(v(["ab", "cd"], 0, 0)));
		expect(press("\x1b[106;7u", v(["ab", "cd"], 0, 0))).toEqual(moved(v(["ab", "cd"], 1, 2)));
	});

	test("motions never change the text", () => {
		const outcome = press("\x0c", v(["abc"], 0, 1));
		expect(outcome.kind === "view" ? outcome.view.lines : null).toEqual(["abc"]);
	});
});

describe("selection with Shift", () => {
	test("C-S-h moves one character and starts a selection at the old cursor", () => {
		expect(press("\x1b[104;6u", v(["abc"], 0, 2))).toEqual(moved(v(["abc"], 0, 1), { row: 0, col: 2 }));
	});

	test("a further Shift motion keeps the first anchor", () => {
		expect(press("\x1b[104;6u", v(["abc"], 0, 1), { row: 0, col: 2 })).toEqual(moved(v(["abc"], 0, 0), { row: 0, col: 2 }));
	});

	test("a plain motion keeps the selection", () => {
		expect(press("\x0c", v(["abc"], 0, 1), { row: 0, col: 0 })).toEqual(moved(v(["abc"], 0, 2), { row: 0, col: 0 }));
	});

	test("M-H moves by word and selects", () => {
		expect(press("\x1bH", v(["ab cd"], 0, 3))).toEqual(moved(v(["ab cd"], 0, 0), { row: 0, col: 3 }));
	});

	test("C-M-S-h selects to the line start", () => {
		expect(press("\x1b[104;8u", v(["abc"], 0, 2))).toEqual(moved(v(["abc"], 0, 0), { row: 0, col: 2 }));
	});

	test("a Shift key on a non-motion goes to pi", () => {
		expect(press("\x1b[103;6u", v(["abc"], 0, 1))).toEqual({ kind: "send" });
	});
});

describe("selection keys", () => {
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

	test("C-c and C-x go to pi without a selection", () => {
		expect(press("\x03", v(["abc"], 0, 2))).toEqual({ kind: "send" });
		expect(press("\x18", v(["abc"], 0, 2))).toEqual({ kind: "send" });
	});

	test("an anchor at the cursor selects nothing", () => {
		expect(press("\x03", v(["abc"], 0, 2), { row: 0, col: 2 })).toEqual({ kind: "send" });
	});
});

describe("keys that go to pi", () => {
	test("text, Escape, Enter, and pi's own keys go to pi", () => {
		for (const key of ["a", "\x1b", "\r", "\x16", "\x1a", "\x7f", "\x1b\x7f"]) {
			expect(press(key, v(["x"]))).toEqual({ kind: "send" });
		}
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

import { describe, expect, test } from "bun:test";
import { DEFAULTS } from "../defaults";
import { ModalController, type Outcome, walkCursor } from "../controller";
import { buildKeymap } from "../keymap";
import { parseKey } from "../keys";
import type { View } from "../vim";

const keymap = buildKeymap(DEFAULTS);
const v = (lines: string[], row = 0, col = 0): View => ({ lines, row, col });
const normal = (): ModalController => {
	const controller = new ModalController(() => keymap);
	controller.mode = "normal";
	return controller;
};
const press = (controller: ModalController, data: string, view: View, busy = false): Outcome =>
	controller.handle(data, parseKey(data), view, busy);

// Type each character of seq in turn; return the view after the last key that changed it.
function type(controller: ModalController, seq: string, view: View): View {
	let current = view;
	for (const ch of seq) {
		const outcome = press(controller, ch, current);
		if (outcome.kind === "view") current = outcome.view;
	}
	return current;
}

describe("insert mode", () => {
	test("C-a and C-e do nothing in Insert", () => {
		const controller = new ModalController(() => keymap);
		expect(press(controller, "\x01", v(["abc"], 0, 1))).toEqual({ kind: "none" });
		expect(press(controller, "\x05", v(["abc"], 0, 1))).toEqual({ kind: "none" });
	});

	test("C-S-h goes to the line start and C-S-l to the line end", () => {
		const controller = new ModalController(() => keymap);
		expect(press(controller, "\x1b[104;6u", v(["abc"], 0, 2))).toEqual({ kind: "view", view: v(["abc"], 0, 0), mode: "insert" });
		expect(press(controller, "\x1b[108;6u", v(["abc"], 0, 1))).toEqual({ kind: "view", view: v(["abc"], 0, 3), mode: "insert" });
	});

	test("C-h moves the cursor left and does not delete", () => {
		const controller = new ModalController(() => keymap);
		const outcome = press(controller, "\x08", v(["abc"], 0, 2));
		expect(outcome).toEqual({ kind: "view", view: v(["abc"], 0, 1), mode: "insert" });
	});

	test("M-j moves to the next paragraph", () => {
		const controller = new ModalController(() => keymap);
		const outcome = press(controller, "\x1bj", v(["a", "", "b"]));
		expect(outcome).toMatchObject({ kind: "view", view: { row: 1, col: 0 } });
	});

	test("ordinary text is passed to pi", () => {
		expect(press(new ModalController(() => keymap), "a", v(["x"]))).toEqual({ kind: "send" });
	});

	test("Escape leaves insert mode and steps left, when the agent is idle", () => {
		const controller = new ModalController(() => keymap);
		const outcome = press(controller, "\x1b", v(["abc"], 0, 2));
		expect(outcome).toEqual({ kind: "view", view: v(["abc"], 0, 1), mode: "normal" });
		expect(controller.mode).toBe("normal");
	});

	test("Escape goes to pi while the agent runs, so it interrupts", () => {
		const controller = new ModalController(() => keymap);
		expect(press(controller, "\x1b", v(["abc"]), true)).toEqual({ kind: "send" });
		expect(controller.mode).toBe("insert");
	});
});

describe("normal mode motions", () => {
	test("counts repeat a motion", () => {
		expect(type(normal(), "2w", v(["one two three"]))).toMatchObject({ col: 8 });
	});

	test("G and gg go to the last and first lines", () => {
		const controller = normal();
		expect(type(controller, "G", v(["a", "b", "c"]))).toMatchObject({ row: 2 });
		expect(type(controller, "gg", v(["a", "b", "c"], 2))).toMatchObject({ row: 0 });
	});

	test("M-j moves to the next paragraph in Normal mode", () => {
		const outcome = press(normal(), "\x1bj", v(["a", "", "b"]));
		expect(outcome).toMatchObject({ kind: "view", view: { row: 1 } });
	});

	test("unbound keys are ignored", () => {
		expect(press(normal(), "Q", v(["a"]))).toEqual({ kind: "none" });
	});
});

describe("normal mode edits", () => {
	test("x deletes a character and a count deletes several", () => {
		expect(type(normal(), "x", v(["abc"], 0, 1))).toMatchObject({ lines: ["ac"] });
		expect(type(normal(), "3x", v(["abcdef"]))).toMatchObject({ lines: ["def"] });
	});

	test("dw deletes a word; d$ deletes to the end of the line", () => {
		expect(type(normal(), "dw", v(["foo bar"])).lines).toEqual(["bar"]);
		expect(type(normal(), "d$", v(["hello world"], 0, 5)).lines).toEqual(["hello"]);
	});

	test("cw enters Insert mode on the word", () => {
		const controller = normal();
		const view = type(controller, "cw", v(["foo bar"]));
		expect(view.lines).toEqual([" bar"]);
		expect(controller.mode).toBe("insert");
	});

	test("a count before dd deletes that many lines", () => {
		expect(type(normal(), "2dd", v(["a", "b", "c"])).lines).toEqual(["c"]);
	});

	test("yy then p pastes the line below", () => {
		expect(type(normal(), "yyp", v(["a", "b"])).lines).toEqual(["a", "a", "b"]);
	});

	test("dd then p moves the deleted line back", () => {
		expect(type(normal(), "ddp", v(["a", "b", "c"])).lines).toEqual(["b", "a", "c"]);
	});

	test("o opens a line below and enters Insert mode", () => {
		const controller = normal();
		const view = type(controller, "o", v(["a"]));
		expect(view).toEqual(v(["a", ""], 1, 0));
		expect(controller.mode).toBe("insert");
	});

	test("A enters Insert mode at the end of the line", () => {
		const controller = normal();
		expect(type(controller, "A", v(["abc"], 0, 0))).toMatchObject({ col: 3 });
		expect(controller.mode).toBe("insert");
	});

	test("u restores the text before the last edit", () => {
		const controller = normal();
		const edited = type(controller, "x", v(["abc"], 0, 1));
		expect(edited.lines).toEqual(["ac"]);
		expect(type(controller, "u", edited).lines).toEqual(["abc"]);
	});
});

describe("insert mode keys from the shared list", () => {
	test("C-l moves right, M-h and M-l move by word, M-j and M-k by paragraph", () => {
		const controller = new ModalController(() => keymap);
		let view = v(["ab cd", "", "ef"], 0, 0);
		view = (press(controller, "\x0c", view) as { view: View }).view;
		expect(view.col).toBe(1);
		view = (press(controller, "\x1bl", view) as { view: View }).view;
		expect(view).toMatchObject({ row: 0, col: 3 });
		view = (press(controller, "\x1bh", view) as { view: View }).view;
		expect(view).toMatchObject({ row: 0, col: 0 });
		view = (press(controller, "\x1bj", view) as { view: View }).view;
		expect(view).toMatchObject({ row: 1, col: 0 });
		view = v(["a", "", "b"], 2, 0);
		view = (press(controller, "\x1bk", view) as { view: View }).view;
		expect(view).toMatchObject({ row: 1, col: 0 });
	});
});

describe("insert mode word delete", () => {
	test("M-<backspace> is sent to pi, which deletes the word", () => {
		const controller = new ModalController(() => keymap);
		expect(press(controller, "\x1b\x7f", v(["ab cd"], 0, 5))).toEqual({ kind: "send" });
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

describe("keys Normal mode passes to pi", () => {
	test("copy, paste, undo, submit, and Ctrl-C stay with pi", () => {
		for (const key of ["\x03", "\x18", "\x16", "\x1a", "\r"]) {
			expect(press(normal(), key, v(["a"]))).toEqual({ kind: "send" });
		}
	});

	test("Escape goes to pi only while the agent runs", () => {
		expect(press(normal(), "\x1b", v(["a"]))).toEqual({ kind: "none" });
		expect(press(normal(), "\x1b", v(["a"]), true)).toEqual({ kind: "send" });
	});
});

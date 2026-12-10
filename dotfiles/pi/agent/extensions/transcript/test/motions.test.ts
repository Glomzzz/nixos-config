import { describe, expect, test } from "bun:test";
import { actionFor, buildViewKeymap, VIEW_KEYS } from "../keymap";
import { applyMotion, clampCursor, MOTION_ACTIONS } from "../motions";

// Row 0 "you", rows 1-2 body, row 3 blank, row 4 "pi", row 5 body.
const lines = ["  alpha beta", "  gamma", "", "pi", "  delta epsilon  "];

describe("clampCursor", () => {
	test("keeps the cursor on a character of its row", () => {
		expect(clampCursor(lines, { row: 9, col: 99 })).toEqual({ row: 4, col: 16 });
		expect(clampCursor(lines, { row: 0, col: -3 })).toEqual({ row: 0, col: 0 });
	});

	test("an empty row has column 0", () => {
		expect(clampCursor(lines, { row: 2, col: 5 })).toEqual({ row: 2, col: 0 });
	});
});

describe("character and line motions", () => {
	test("left and right stop at the ends of the row", () => {
		expect(applyMotion("char-right", lines, { row: 1, col: 6 })).toEqual({ row: 1, col: 6 });
		expect(applyMotion("char-right", lines, { row: 1, col: 5 })).toEqual({ row: 1, col: 6 });
		expect(applyMotion("char-left", lines, { row: 0, col: 0 })).toEqual({ row: 0, col: 0 });
	});

	test("C-M-h and C-M-l go to the start and end of the row", () => {
		expect(applyMotion("line-start", lines, { row: 0, col: 7 })).toEqual({ row: 0, col: 0 });
		expect(applyMotion("line-end", lines, { row: 0, col: 0 })).toEqual({ row: 0, col: 11 });
	});

	test("C-j and C-k keep the column and clamp it to the new row", () => {
		expect(applyMotion("line-down", lines, { row: 0, col: 9 })).toEqual({ row: 1, col: 6 });
		expect(applyMotion("line-up", lines, { row: 4, col: 14 })).toEqual({ row: 3, col: 1 });
	});

	test("C-M-k and C-M-j go to the first and last rows", () => {
		expect(applyMotion("buffer-start", lines, { row: 4, col: 3 })).toEqual({ row: 0, col: 0 });
		expect(applyMotion("buffer-end", lines, { row: 0, col: 0 })).toEqual({ row: 4, col: 16 });
	});
});

describe("word and paragraph motions", () => {
	test("M-h and M-l move across words", () => {
		expect(applyMotion("word-forward", lines, { row: 0, col: 2 })).toEqual({ row: 0, col: 8 });
		expect(applyMotion("word-backward", lines, { row: 0, col: 8 })).toEqual({ row: 0, col: 2 });
	});

	test("M-l crosses to the next row", () => {
		expect(applyMotion("word-forward", lines, { row: 0, col: 8 })).toEqual({ row: 1, col: 2 });
	});

	test("M-j and M-k move by paragraph, stopping on blank rows", () => {
		expect(applyMotion("paragraph-forward", lines, { row: 0, col: 0 })).toEqual({ row: 2, col: 0 });
		expect(applyMotion("paragraph-backward", lines, { row: 4, col: 0 })).toEqual({ row: 2, col: 0 });
	});
});

describe("actions", () => {
	test("an action the view does not run is not a cursor motion", () => {
		expect(applyMotion("jump-back", lines, { row: 0, col: 0 })).toBeNull();
	});

	test("every motion the view runs has a shared key", () => {
		for (const name of MOTION_ACTIONS) {
			expect(VIEW_KEYS[name]?.length ?? 0).toBeGreaterThan(0);
		}
	});

	test("M-I, M-Y, M-H and M-y are bound to their actions", () => {
		const keymap = buildViewKeymap();
		expect(actionFor(keymap, "M-I")).toBe("buffer-start");
		expect(actionFor(keymap, "M-Y")).toBe("line-start");
		expect(actionFor(keymap, "M-H")).toBe("line-indent-start");
		expect(actionFor(keymap, "M-y")).toBe("word-backward");
	});
});

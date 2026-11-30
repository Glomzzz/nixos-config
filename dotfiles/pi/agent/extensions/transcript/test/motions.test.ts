import { describe, expect, test } from "bun:test";
import { DEFAULTS } from "../../modal-editor/defaults";
import { actionFor, buildKeymap } from "../../modal-editor/keymap";
import { applyMotion, clampCursor, MOTION_ACTIONS } from "../motions";

// Row 0 "you", rows 1-2 body, row 3 blank, row 4 "pi", row 5 body.
const lines = ["  alpha beta", "  gamma", "", "pi", "  delta epsilon  "];
const screen = { top: 0, body: 3 };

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
	test("h and l stop at the ends of the row", () => {
		expect(applyMotion("char-right", lines, { row: 1, col: 6 }, screen)).toEqual({ row: 1, col: 6 });
		expect(applyMotion("char-right", lines, { row: 1, col: 5 }, screen)).toEqual({ row: 1, col: 6 });
		expect(applyMotion("char-left", lines, { row: 0, col: 0 }, screen)).toEqual({ row: 0, col: 0 });
	});

	test("0, ^ and $ move within the row", () => {
		expect(applyMotion("line-start", lines, { row: 0, col: 7 }, screen)).toEqual({ row: 0, col: 0 });
		expect(applyMotion("first-non-blank", lines, { row: 0, col: 7 }, screen)).toEqual({ row: 0, col: 2 });
		expect(applyMotion("line-end", lines, { row: 0, col: 0 }, screen)).toEqual({ row: 0, col: 11 });
	});

	test("j and k keep the column and clamp it to the new row", () => {
		expect(applyMotion("line-down", lines, { row: 0, col: 9 }, screen)).toEqual({ row: 1, col: 6 });
		expect(applyMotion("line-up", lines, { row: 4, col: 14 }, screen)).toEqual({ row: 3, col: 1 });
	});

	test("gg and G go to the first and last rows, on the first non-blank", () => {
		expect(applyMotion("buffer-end", lines, { row: 0, col: 0 }, screen)).toEqual({ row: 4, col: 2 });
		expect(applyMotion("buffer-start", lines, { row: 4, col: 3 }, screen)).toEqual({ row: 0, col: 2 });
	});
});

describe("word motions", () => {
	test("w and b move across words", () => {
		expect(applyMotion("word-forward", lines, { row: 0, col: 2 }, screen)).toEqual({ row: 0, col: 8 });
		expect(applyMotion("word-backward", lines, { row: 0, col: 8 }, screen)).toEqual({ row: 0, col: 2 });
	});

	test("w crosses to the next row", () => {
		expect(applyMotion("word-forward", lines, { row: 0, col: 8 }, screen)).toEqual({ row: 1, col: 2 });
	});

	test("e moves to the end of the word", () => {
		expect(applyMotion("word-end", lines, { row: 0, col: 2 }, screen)).toEqual({ row: 0, col: 6 });
	});

	test("W, B, and E use big words", () => {
		expect(applyMotion("WORD-end", lines, { row: 0, col: 2 }, screen)).toEqual({ row: 0, col: 6 });
		expect(applyMotion("WORD-forward", lines, { row: 0, col: 2 }, screen)).toEqual({ row: 0, col: 8 });
	});
});

describe("paragraph motions", () => {
	test("} and { stop on blank rows", () => {
		expect(applyMotion("paragraph-forward", lines, { row: 0, col: 0 }, screen)).toEqual({ row: 2, col: 0 });
		expect(applyMotion("paragraph-backward", lines, { row: 4, col: 0 }, screen)).toEqual({ row: 2, col: 0 });
	});
});

describe("screen motions", () => {
	test("half and whole pages move by the body size", () => {
		expect(applyMotion("half-page-down", lines, { row: 0, col: 0 }, screen)).toEqual({ row: 1, col: 0 });
		expect(applyMotion("page-down", lines, { row: 0, col: 0 }, screen)).toEqual({ row: 2, col: 0 });
		expect(applyMotion("page-up", lines, { row: 4, col: 0 }, screen)).toEqual({ row: 2, col: 0 });
	});

	test("H, M, and L go to the top, middle, and bottom rows on screen", () => {
		const view = { top: 1, body: 3 };
		expect(applyMotion("screen-top", lines, { row: 4, col: 0 }, view)).toEqual({ row: 1, col: 2 });
		expect(applyMotion("screen-middle", lines, { row: 4, col: 0 }, view)).toEqual({ row: 2, col: 0 });
		expect(applyMotion("screen-bottom", lines, { row: 1, col: 0 }, view)).toEqual({ row: 3, col: 0 });
	});

	test("the bottom row is the last row when the transcript is short", () => {
		expect(applyMotion("screen-bottom", lines, { row: 0, col: 0 }, { top: 0, body: 30 })).toEqual({ row: 4, col: 2 });
	});
});

describe("actions", () => {
	test("an action the view does not run is not a cursor motion", () => {
		expect(applyMotion("jump-back", lines, { row: 0, col: 0 }, screen)).toBeNull();
	});

	test("every action the view runs has a key in the shared motion list", () => {
		const shared = DEFAULTS.actions;
		for (const name of MOTION_ACTIONS.concat(["line-scroll-down", "line-scroll-up"])) {
			expect(shared[name]?.motion?.length ?? 0).toBeGreaterThan(0);
		}
	});

	test("the shared list binds the screen keys in Motion state", () => {
		const keymap = buildKeymap(DEFAULTS);
		expect(actionFor(keymap, "motion", "H")).toBe("screen-top");
		expect(actionFor(keymap, "motion", "M")).toBe("screen-middle");
		expect(actionFor(keymap, "motion", "L")).toBe("screen-bottom");
	});
});

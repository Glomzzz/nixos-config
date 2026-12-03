import { describe, expect, test } from "bun:test";
import {
	graphemeStarts,
	hasSelection,
	highlightRendered,
	isDeleteInput,
	isTextInput,
	keepsSelection,
	removeSelection,
	selectedCols,
	selectedText,
} from "../selection";

const ON = "\x1b[48;5;239m";
const OFF = "\x1b[49m";
const lines = ["alpha", "beta", "gamma"];

describe("selectedText", () => {
	test("within one line", () => {
		expect(selectedText(lines, { row: 0, col: 1 }, { row: 0, col: 4 })).toBe("lph");
	});

	test("across lines, with the anchor after the cursor", () => {
		expect(selectedText(lines, { row: 2, col: 2 }, { row: 0, col: 3 })).toBe("ha\nbeta\nga");
	});

	test("an anchor at the cursor selects nothing", () => {
		expect(hasSelection({ row: 1, col: 1 }, { row: 1, col: 1 })).toBe(false);
		expect(hasSelection(null, { row: 1, col: 1 })).toBe(false);
		expect(hasSelection({ row: 1, col: 0 }, { row: 1, col: 1 })).toBe(true);
	});
});

describe("removeSelection", () => {
	test("removes text within one line", () => {
		expect(removeSelection(["alpha"], { row: 0, col: 1 }, { row: 0, col: 4 })).toEqual({ lines: ["aa"], at: { row: 0, col: 1 } });
	});

	test("joins the first and last lines across a span", () => {
		expect(removeSelection(lines, { row: 2, col: 2 }, { row: 0, col: 2 })).toEqual({ lines: ["almma"], at: { row: 0, col: 2 } });
	});
});

describe("selectedCols", () => {
	test("each line of a span gets its own columns", () => {
		const anchor = { row: 0, col: 2 };
		const cursor = { row: 1, col: 1 };
		expect(selectedCols(lines, anchor, cursor, 0)).toEqual({ from: 2, to: 5 });
		expect(selectedCols(lines, anchor, cursor, 1)).toEqual({ from: 0, to: 1 });
		expect(selectedCols(lines, anchor, cursor, 2)).toBeNull();
	});

	test("no selection gives no columns", () => {
		expect(selectedCols(lines, { row: 0, col: 1 }, { row: 0, col: 1 }, 0)).toBeNull();
	});
});

describe("input that replaces a selection", () => {
	test("printable text and a paste replace it", () => {
		expect(isTextInput("a")).toBe(true);
		expect(isTextInput("é")).toBe(true);
		expect(isTextInput("\x1b[200~pasted\x1b[201~")).toBe(true);
	});

	test("Enter, Escape, arrows, and control keys are not text", () => {
		expect(isTextInput("\r")).toBe(false);
		expect(isTextInput("\x1b")).toBe(false);
		expect(isTextInput("\x1b[D")).toBe(false);
		expect(isTextInput("\x7f")).toBe(false);
	});

	test("Backspace and Delete remove it", () => {
		expect(isDeleteInput("\x7f")).toBe(true);
		expect(isDeleteInput("\x1b[3~")).toBe(true);
		expect(isDeleteInput("a")).toBe(false);
	});

	test("arrows, Home, End, and paging keep it", () => {
		expect(keepsSelection("\x1b[D")).toBe(true);
		expect(keepsSelection("\x1b[1;5C")).toBe(true);
		expect(keepsSelection("\x1b[5~")).toBe(true);
		expect(keepsSelection("\r")).toBe(false);
		expect(keepsSelection("a")).toBe(false);
	});
});

describe("graphemeStarts", () => {
	test("counts a combining mark with its base", () => {
		expect(graphemeStarts("ab")).toEqual([0, 1]);
		expect(graphemeStarts("e\u0301x")).toEqual([0, 2]);
	});
});

describe("highlightRendered", () => {
	test("marks the selected cells after the left padding", () => {
		expect(highlightRendered(" ab cd ", 1, [true, true, false, false, false])).toBe(" " + ON + "ab" + OFF + " cd ");
	});

	test("marks a selection that runs to the end of the line", () => {
		expect(highlightRendered("ab", 0, [true, true])).toBe(ON + "ab" + OFF);
	});

	test("keeps pi-tui's cursor markers, and sets the background again after them", () => {
		const start = "\x1b_pi:fc\x07";
		const end = "\x1b_pi:/fc\x07";
		expect(highlightRendered(start + "a" + end + "bc", 0, [true, false, false])).toBe(start + ON + "a" + end + ON + OFF + "bc");
	});

	test("a line with nothing selected is unchanged", () => {
		expect(highlightRendered(" abc ", 1, [false, false, false])).toBe(" abc ");
	});
});

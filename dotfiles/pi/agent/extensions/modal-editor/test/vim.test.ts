import { describe, expect, test } from "bun:test";
import * as vim from "../vim";
import type { View } from "../vim";

const v = (lines: string[], row = 0, col = 0): View => ({ lines, row, col });

describe("word motions", () => {
	test("w moves to the next word start, across lines", () => {
		expect(vim.wordForward(v(["foo bar"]), 1)).toEqual({ row: 0, col: 4, kind: "exclusive" });
		expect(vim.wordForward(v(["foo", "bar"]), 1)).toEqual({ row: 1, col: 0, kind: "exclusive" });
	});

	test("b moves back to the previous word start", () => {
		expect(vim.wordBackward(v(["foo bar"], 0, 4), 1)).toMatchObject({ row: 0, col: 0 });
	});

	test("e moves to the end of the word", () => {
		expect(vim.wordEnd(v(["foo bar"]), 1)).toMatchObject({ row: 0, col: 2 });
	});

	test("punctuation is its own word; W is not", () => {
		expect(vim.wordForward(v(["a.b c"]), 1)).toMatchObject({ col: 1 });
		expect(vim.WORDForward(v(["a.b c"]), 1)).toMatchObject({ col: 4 });
	});
});

describe("paragraph and line motions", () => {
	test("} stops at the next blank line and { at the previous one", () => {
		const lines = ["a", "b", "", "c"];
		expect(vim.paragraphForward(v(lines), 1)).toMatchObject({ row: 2, col: 0 });
		expect(vim.paragraphBackward(v(lines, 3), 1)).toMatchObject({ row: 2, col: 0 });
	});

	test("} in the last paragraph goes to the end of the last line", () => {
		expect(vim.paragraphForward(v(["a", "bc"]), 1)).toMatchObject({ row: 1, col: 2 });
	});

	test("counts move rows and clamp at the ends", () => {
		expect(vim.down(v(["a", "b", "c"]), 5).row).toBe(2);
		expect(vim.bufferEnd(v(["a", "b", "c"]), 1).row).toBe(2);
		expect(vim.bufferStart(v(["a", "b", "c"], 2), 1).row).toBe(0);
	});
});

describe("operators", () => {
	test("dw deletes a word and keeps the rest", () => {
		const view = v(["foo bar"]);
		const step = vim.operateOn("delete", view, vim.wordForward(view, 1));
		expect(step.view.lines).toEqual(["bar"]);
		expect(step.register).toEqual({ text: "foo ", linewise: false });
	});

	test("dw on the last word deletes through the end of the line", () => {
		const view = v(["foo bar"], 0, 4);
		const step = vim.operateOn("delete", view, vim.wordForward(view, 1));
		expect(step.view.lines).toEqual(["foo "]);
	});

	test("yank keeps the text; linewise delete removes whole lines", () => {
		const lines = ["one", "two", "three"];
		const yank = vim.operateOn("yank", v(lines, 1), { row: 1, col: 0, kind: "linewise" });
		expect(yank.register).toEqual({ text: "two", linewise: true });
		expect(yank.view.lines).toEqual(lines);
		const del = vim.operateOn("delete", v(lines, 1), { row: 1, col: 0, kind: "linewise" });
		expect(del.view.lines).toEqual(["one", "three"]);
	});

	test("paste after a charwise register", () => {
		const step = vim.paste(v(["ab"], 0, 0), { text: "X", linewise: false }, true);
		expect(step.view.lines).toEqual(["aXb"]);
		expect(step.view.col).toBe(1);
	});

	test("paste a linewise register below the cursor line", () => {
		const step = vim.paste(v(["a", "c"]), { text: "b", linewise: true }, true);
		expect(step.view.lines).toEqual(["a", "b", "c"]);
		expect(step.view.row).toBe(1);
	});

	test("offsets round-trip through positions", () => {
		const lines = ["ab", "", "cde"];
		for (let row = 0; row < lines.length; row++) {
			for (let col = 0; col <= lines[row]!.length; col++) {
				expect(vim.positionOf(lines, vim.offsetOf(lines, row, col))).toEqual({ row, col });
			}
		}
	});
});

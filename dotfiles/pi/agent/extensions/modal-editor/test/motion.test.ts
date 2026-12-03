import { describe, expect, test } from "bun:test";
import * as motion from "../motion";
import type { View } from "../motion";

const v = (lines: string[], row = 0, col = 0): View => ({ lines, row, col });

describe("word motions", () => {
	test("w moves to the next word start, across lines", () => {
		expect(motion.wordForward(v(["foo bar"]))).toEqual({ row: 0, col: 4 });
		expect(motion.wordForward(v(["foo", "bar"]))).toEqual({ row: 1, col: 0 });
	});

	test("b moves back to the previous word start", () => {
		expect(motion.wordBackward(v(["foo bar"], 0, 4))).toEqual({ row: 0, col: 0 });
	});

	test("punctuation is its own word", () => {
		expect(motion.wordForward(v(["a.b c"]))).toEqual({ row: 0, col: 1 });
	});
});

describe("paragraph and buffer motions", () => {
	test("paragraph forward stops at the next blank line, backward at the previous one", () => {
		const lines = ["a", "b", "", "c"];
		expect(motion.paragraphForward(v(lines))).toEqual({ row: 2, col: 0 });
		expect(motion.paragraphBackward(v(lines, 3))).toEqual({ row: 2, col: 0 });
	});

	test("paragraph forward in the last paragraph goes to the end of the last line", () => {
		expect(motion.paragraphForward(v(["a", "bc"]))).toEqual({ row: 1, col: 2 });
	});

	test("buffer start and end", () => {
		expect(motion.bufferStart(v(["a", "b", "c"], 2, 1))).toEqual({ row: 0, col: 0 });
		expect(motion.bufferEnd(v(["a", "b", "cd"]))).toEqual({ row: 2, col: 2 });
	});
});

describe("line motions", () => {
	test("up and down move one line and stop at the ends", () => {
		expect(motion.down(v(["a", "b"], 1))).toEqual({ row: 1, col: 0 });
		expect(motion.up(v(["a", "b"], 0))).toEqual({ row: 0, col: 0 });
		expect(motion.down(v(["a", "b"], 0, 0))).toEqual({ row: 1, col: 0 });
	});

	test("line start and end; the end is past the last character", () => {
		expect(motion.lineStart(v(["abc"], 0, 2))).toEqual({ row: 0, col: 0 });
		expect(motion.lineEnd(v(["abc"], 0, 1))).toEqual({ row: 0, col: 3 });
	});
});

describe("offsets", () => {
	test("offsets round-trip through positions", () => {
		const lines = ["ab", "", "cde"];
		for (let row = 0; row < lines.length; row++) {
			for (let col = 0; col <= lines[row]!.length; col++) {
				expect(motion.positionOf(lines, motion.offsetOf(lines, row, col))).toEqual({ row, col });
			}
		}
	});
});

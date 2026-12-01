import { describe, expect, test } from "bun:test";
import { isValidKey, parseKey } from "../keys";

describe("parseKey", () => {
	test("printable characters are themselves", () => {
		expect(parseKey("h")).toBe("h");
		expect(parseKey("W")).toBe("W");
		expect(parseKey("$")).toBe("$");
	});

	test("Ctrl keys use C- notation, and C-h and C-j come from their own bytes", () => {
		expect(parseKey("\x04")).toBe("C-d");
		expect(parseKey("\x08")).toBe("C-h");
		expect(parseKey("\n")).toBe("C-j");
	});

	test("special keys", () => {
		expect(parseKey("\r")).toBe("<enter>");
		expect(parseKey("\x7f")).toBe("<backspace>");
		expect(parseKey("\x1b")).toBe("<escape>");
		expect(parseKey("\x1b[D")).toBe("<left>");
		expect(parseKey("\x1b[1;5D")).toBe("C-<left>");
	});

	test("Alt keys are ESC followed by a character", () => {
		expect(parseKey("\x1bj")).toBe("M-j");
	});

	test("Alt+Backspace is M-<backspace> in both encodings", () => {
		expect(parseKey("\x1b\x7f")).toBe("M-<backspace>");
		expect(parseKey("\x1b[127;3u")).toBe("M-<backspace>");
		expect(parseKey("\x1b[127u")).toBe("<backspace>");
	});

	test("kitty alternate keys and modifyOtherKeys read as Ctrl+Shift letters", () => {
		expect(parseKey("\x1b[104:72;6u")).toBe("C-S-h");
		expect(parseKey("\x1b[27;6;104~")).toBe("C-S-h");
	});

	test("Ctrl+Shift letters are C-S- keys", () => {
		expect(parseKey("\x1b[104;6u")).toBe("C-S-h");
		expect(parseKey("\x1b[108;6u")).toBe("C-S-l");
		expect(isValidKey("C-S-h")).toBe(true);
	});

	test("kitty CSI u sequences", () => {
		expect(parseKey("\x1b[99;5u")).toBe("C-c");
		expect(parseKey("\x1b[106;3u")).toBe("M-j");
	});

	test("pasted text and unknown sequences are not single keys", () => {
		expect(parseKey("hello")).toBeNull();
		expect(parseKey("\x1b[999~")).toBeNull();
	});
});

describe("isValidKey", () => {
	test("accepts the shared notation", () => {
		for (const key of ["h", "C-h", "M-j", "C-<right>", "<escape>", "gg", "M-<", "M-<backspace>", "$"]) {
			expect(isValidKey(key)).toBe(true);
		}
	});

	test("rejects malformed keys", () => {
		for (const key of ["", "<nope>", "C-<nope>", "ctrl-h", "<left", "hello world"]) {
			expect(isValidKey(key)).toBe(false);
		}
	});
});

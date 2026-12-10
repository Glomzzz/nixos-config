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

	test("Ctrl+Alt letters are C-M- keys, with S- after M- for Shift", () => {
		expect(parseKey("\x1b[104;7u")).toBe("C-M-h");
		expect(parseKey("\x1b[108;7u")).toBe("C-M-l");
		expect(parseKey("\x1b[104;8u")).toBe("C-M-S-h");
		expect(parseKey("\x1b[121;7u")).toBe("C-M-y");
	});

	test("Alt+Shift letters are uppercase M- keys", () => {
		expect(parseKey("\x1b[104;4u")).toBe("M-H");
	});

	test("named keys keep their Ctrl and Alt prefixes", () => {
		expect(parseKey("\x1b[9;5u")).toBe("C-<tab>");
		expect(parseKey("\x1b[13;3u")).toBe("M-<enter>");
		expect(parseKey("\t")).toBe("<tab>");
	});

	test("kitty CSI u sequences", () => {
		expect(parseKey("\x1b[99;5u")).toBe("C-c");
		expect(parseKey("\x1b[106;3u")).toBe("M-j");
	});

	test("Shift on cursor keys, as keyd's selection layer sends them", () => {
		expect(parseKey("\x1b[1;2D")).toBe("S-<left>");
		expect(parseKey("\x1b[1;6C")).toBe("C-S-<right>");
		expect(parseKey("\x1b[1;2H")).toBe("S-<home>");
		expect(parseKey("\x1b[1;6F")).toBe("C-S-<end>");
		expect(parseKey("\x1b[5;2~")).toBe("S-<prior>");
		expect(parseKey("\x1b[Z")).toBe("S-<tab>");
		expect(parseKey("\x1b[9;6u")).toBe("C-S-<tab>");
	});

	test("Alt+Space is M-SPC in both encodings", () => {
		expect(parseKey("\x1b ")).toBe("M-SPC");
		expect(parseKey("\x1b[32;3u")).toBe("M-SPC");
		expect(isValidKey("M-SPC")).toBe(true);
		expect(isValidKey("C-S-<tab>")).toBe(true);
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

	test("accepts the Ctrl+Alt and tab notation", () => {
		for (const key of ["C-M-h", "C-M-S-h", "<tab>", "C-<tab>"]) {
			expect(isValidKey(key)).toBe(true);
		}
	});

	test("rejects malformed keys", () => {
		for (const key of ["", "<nope>", "C-<nope>", "ctrl-h", "<left", "hello world"]) {
			expect(isValidKey(key)).toBe(false);
		}
	});
});

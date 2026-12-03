import { describe, expect, test } from "bun:test";
import { ModalController, type Outcome } from "../controller";
import { DEFAULTS } from "../defaults";
import { buildKeymap } from "../keymap";
import { parseKey } from "../keys";
import type { View } from "../motion";

const keymap = buildKeymap(DEFAULTS);
const v = (lines: string[]): View => ({ lines, row: 0, col: 0 });
const press = (data: string, lines: string[], map = keymap): Outcome => new ModalController(() => map).handle(parseKey(data), v(lines));

describe("Ctrl+G", () => {
	test("clears the prompt when it has text", () => {
		expect(press("\x07", ["abc"])).toEqual({ kind: "clear" });
	});

	test("does nothing on an empty prompt", () => {
		expect(press("\x07", [""])).toEqual({ kind: "none" });
	});

	test("with clear unbound, Ctrl+G goes to pi", () => {
		const noClear = buildKeymap(DEFAULTS, { actions: { clear: { default: [] } } });
		expect(press("\x07", ["abc"], noClear)).toEqual({ kind: "send" });
	});
});

describe("Ctrl+Q", () => {
	test("quits when the prompt is empty", () => {
		expect(press("\x11", [""])).toEqual({ kind: "quit" });
	});

	test("with text, does nothing: clearing is Ctrl+G", () => {
		expect(press("\x11", ["abc"])).toEqual({ kind: "none" });
	});

	test("blank lines count as text, as pi's own empty check does", () => {
		expect(press("\x11", ["", ""])).toEqual({ kind: "none" });
	});
});

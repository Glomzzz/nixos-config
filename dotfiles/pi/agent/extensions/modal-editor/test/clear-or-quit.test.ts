import { describe, expect, test } from "bun:test";
import { ModalController, type Outcome } from "../controller";
import { DEFAULTS } from "../defaults";
import { buildKeymap } from "../keymap";
import { parseKey } from "../keys";
import type { View } from "../vim";

const keymap = buildKeymap(DEFAULTS);
const v = (lines: string[]): View => ({ lines, row: 0, col: 0 });
const pressCtrlQ = (mode: "insert" | "normal", lines: string[]): Outcome => {
	const controller = new ModalController(() => keymap);
	controller.mode = mode;
	return controller.handle("\x11", parseKey("\x11"), v(lines), false);
};

describe("Ctrl+Q", () => {
	test("with clear unbound, Ctrl+Q on a prompt with text does nothing", () => {
		const noClear = buildKeymap(DEFAULTS, { actions: { clear: { normal: [], insert: [] } } });
		const controller = new ModalController(() => noClear);
		expect(controller.handle("\x11", parseKey("\x11"), v(["abc"]), false)).toEqual({ kind: "none" });
	});

	test("clears the prompt when it has text, in Insert and Normal", () => {
		expect(pressCtrlQ("insert", ["abc"])).toEqual({ kind: "clear" });
		expect(pressCtrlQ("normal", ["abc"])).toEqual({ kind: "clear" });
	});

	test("quits when the prompt is empty, in Insert and Normal", () => {
		expect(pressCtrlQ("insert", [""])).toEqual({ kind: "quit" });
		expect(pressCtrlQ("normal", [""])).toEqual({ kind: "quit" });
	});

	test("blank lines count as text, as pi's own empty check does", () => {
		expect(pressCtrlQ("insert", ["", ""])).toEqual({ kind: "clear" });
	});
});

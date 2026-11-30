import { describe, expect, test } from "bun:test";
import { DEFAULTS } from "../defaults";
import { actionFor, buildKeymap, hasPrefix } from "../keymap";

describe("buildKeymap", () => {
	test("defaults bind the shared motions without issues", () => {
		const keymap = buildKeymap(DEFAULTS);
		expect(keymap.issues).toEqual([]);
		expect(actionFor(keymap, "normal", "j")).toBe("line-down");
		expect(actionFor(keymap, "insert", "C-h")).toBe("char-left");
		expect(actionFor(keymap, "normal", "gg")).toBe("buffer-start");
	});

	test("a user state replaces that action's keys in that state only", () => {
		const keymap = buildKeymap(DEFAULTS, { actions: { "line-down": { normal: ["J"] } } });
		expect(actionFor(keymap, "normal", "J")).toBe("line-down");
		expect(actionFor(keymap, "normal", "j")).toBeUndefined();
		expect(actionFor(keymap, "insert", "C-j")).toBe("line-down");
	});

	test("an empty list unbinds the action in that state", () => {
		const keymap = buildKeymap(DEFAULTS, { actions: { "page-down": { normal: [] } } });
		expect(actionFor(keymap, "normal", "C-f")).toBeUndefined();
	});

	test("reports bad states, keys, and shapes, and keeps the valid entries", () => {
		const keymap = buildKeymap(DEFAULTS, {
			actions: { "line-down": { bogus: ["x"], normal: ["<nope>", "J"] }, "word-forward": "w" },
		});
		expect(keymap.issues.some((issue) => issue.includes("unknown state bogus"))).toBe(true);
		expect(keymap.issues.some((issue) => issue.includes("invalid key"))).toBe(true);
		expect(keymap.issues.some((issue) => issue.startsWith("word-forward: expected an object"))).toBe(true);
		expect(actionFor(keymap, "normal", "J")).toBe("line-down");
	});

	test("reports two actions bound to one key; the later one wins", () => {
		const keymap = buildKeymap(DEFAULTS, { actions: { "char-left": { normal: ["j"] } } });
		expect(keymap.issues.some((issue) => issue.startsWith("normal j:"))).toBe(true);
		expect(actionFor(keymap, "normal", "j")).toBeDefined();
	});

	test("hasPrefix finds multi-key bindings", () => {
		const keymap = buildKeymap(DEFAULTS);
		expect(hasPrefix(keymap, "normal", "g")).toBe(true);
		expect(hasPrefix(keymap, "normal", "j")).toBe(false);
	});

	test("a file that is not an object is reported", () => {
		expect(buildKeymap(DEFAULTS, 42).issues.length).toBe(1);
	});
});

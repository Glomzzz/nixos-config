import { describe, expect, test } from "bun:test";
import { DEFAULTS } from "../defaults";
import { actionFor, actionsFor, buildKeymap } from "../keymap";

describe("buildKeymap", () => {
	test("defaults bind the shared keys without issues", () => {
		const keymap = buildKeymap(DEFAULTS);
		expect(keymap.issues).toEqual([]);
		expect(actionFor(keymap, "default", "M-h")).toBe("char-left");
		expect(actionFor(keymap, "default", "M-I")).toBe("buffer-start");
		expect(actionFor(keymap, "default", "M-SPC")).toBe("select-toggle");
		expect(actionFor(keymap, "default", "C-g")).toBe("clear");
		expect(actionFor(keymap, "default", "C-q")).toBe("quit");
		expect(actionFor(keymap, "completion", "C-p")).toBe("completion-previous");
		expect(actionFor(keymap, "completion", "<tab>")).toBe("completion-accept");
		expect(actionFor(keymap, "completion", "C-g")).toBe("completion-cancel");
	});

	test("a user state replaces that action's keys in that state only", () => {
		const keymap = buildKeymap(DEFAULTS, { actions: { "line-down": { default: ["J"] } } });
		expect(actionFor(keymap, "default", "J")).toBe("line-down");
		expect(actionFor(keymap, "default", "M-j")).toBeUndefined();
		expect(actionFor(keymap, "completion", "C-n")).toBe("completion-next");
	});

	test("an empty list unbinds the action in that state", () => {
		const keymap = buildKeymap(DEFAULTS, { actions: { quit: { default: [] } } });
		expect(actionFor(keymap, "default", "C-q")).toBeUndefined();
	});

	test("reports bad states, keys, and shapes, and keeps the valid entries", () => {
		const keymap = buildKeymap(DEFAULTS, {
			actions: { "line-down": { normal: ["x"], default: ["<nope>", "J"] }, "word-forward": "w" },
		});
		expect(keymap.issues.some((issue) => issue.includes("unknown state normal"))).toBe(true);
		expect(keymap.issues.some((issue) => issue.includes("invalid key"))).toBe(true);
		expect(keymap.issues.some((issue) => issue.startsWith("word-forward: expected an object"))).toBe(true);
		expect(actionFor(keymap, "default", "J")).toBe("line-down");
	});

	test("two actions bound to one key are both listed; actionFor takes the later one", () => {
		const keymap = buildKeymap(DEFAULTS, { actions: { "char-left": { default: ["M-j"] } } });
		expect(actionsFor(keymap, "default", "M-j").sort()).toEqual(["char-left", "line-down"]);
		expect(actionFor(keymap, "default", "M-j")).toBeDefined();
	});

	test("a file that is not an object is reported", () => {
		expect(buildKeymap(DEFAULTS, 42).issues.length).toBe(1);
	});
});

import { describe, expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { renderMotionBinds, SHARED_KEYS_PATH } from "../gen-motion-binds";

const here = dirname(fileURLToPath(import.meta.url));
const committed = readFileSync(join(here, "../motion-keys.fish"), "utf8");
const keysJson = readFileSync(SHARED_KEYS_PATH, "utf8");

describe("motion-keys.fish", () => {
	test("matches the generator, so keys.json and the file agree", () => {
		expect(committed).toBe(renderMotionBinds(keysJson));
	});

	test("a plain motion key keeps the selection", () => {
		expect(committed).toContain("bind ctrl-h backward-char\n");
		expect(committed).not.toContain("end-selection");
	});

	test("a shifted motion key starts or extends a selection through __motion_shift", () => {
		expect(committed).toContain("bind ctrl-shift-h '__motion_shift backward-char'\n");
		expect(committed).toContain("bind alt-K '__motion_shift __motion_paragraph_backward'\n");
	});

	test("clear and quit take no selection", () => {
		expect(committed).toContain("bind ctrl-g __motion_clear\n");
		expect(committed).toContain("bind ctrl-q __motion_quit\n");
	});
});

import { describe, expect, test } from "bun:test";
import { existsSync, readFileSync } from "node:fs";
import { DEFAULTS } from "../defaults";

// The shared motion file lives in the dotfiles repo.  Outside the repo the test is skipped.
const shared = new URL("../../../../../motion/keys.json", import.meta.url).pathname;

describe("defaults", () => {
	test.skipIf(!existsSync(shared))("shared motion actions match dotfiles/motion/keys.json", () => {
		const actions = JSON.parse(readFileSync(shared, "utf8")).actions as Record<string, unknown>;
		for (const [name, bindings] of Object.entries(actions)) {
			expect(DEFAULTS.actions[name]).toEqual(bindings as never);
		}
	});
});

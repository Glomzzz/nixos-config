import { describe, expect, test } from "bun:test";
import { existsSync, readFileSync } from "node:fs";
import { DEFAULTS } from "../defaults";
import { renderSharedActions } from "../gen-shared-actions";

// The shared motion file lives in the dotfiles repo.  Outside the repo the test is skipped.
const shared = new URL("../../../../../motion/keys.json", import.meta.url).pathname;

describe("defaults", () => {
	test.skipIf(!existsSync(shared))("shared-actions.ts is the generator output for keys.json", () => {
		expect(readFileSync(new URL("../shared-actions.ts", import.meta.url), "utf8")).toBe(renderSharedActions(readFileSync(shared, "utf8")));
	});

	test.skipIf(!existsSync(shared))("shared motion actions match dotfiles/motion/keys.json", () => {
		const actions = JSON.parse(readFileSync(shared, "utf8")).actions as Record<string, unknown>;
		for (const [name, bindings] of Object.entries(actions)) {
			expect(DEFAULTS.actions[name]).toEqual(bindings as never);
		}
	});
});

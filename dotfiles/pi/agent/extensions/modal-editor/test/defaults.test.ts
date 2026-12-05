import { describe, expect, test } from "bun:test";
import { existsSync, mkdtempSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DEFAULTS } from "../defaults";

// The shared motion file lives in the dotfiles repo.  Outside the repo the test is skipped.
const shared = new URL("../../../../../motion/keys.json", import.meta.url).pathname;
const generator = new URL("../gen-shared-actions.nu", import.meta.url).pathname;

describe("defaults", () => {
	test.skipIf(!existsSync(shared))("shared-actions.ts is the generator output for keys.json", () => {
		const out = join(mkdtempSync(join(tmpdir(), "shared-actions-")), "shared-actions.ts");
		const run = Bun.spawnSync(["nu", "--no-config-file", generator, "--out", out]);
		expect(run.exitCode).toBe(0);
		expect(readFileSync(out, "utf8")).toBe(readFileSync(new URL("../shared-actions.ts", import.meta.url), "utf8"));
	});

	test.skipIf(!existsSync(shared))("shared motion actions match dotfiles/motion/keys.json", () => {
		const actions = JSON.parse(readFileSync(shared, "utf8")).actions as Record<string, unknown>;
		for (const [name, bindings] of Object.entries(actions)) {
			expect(DEFAULTS.actions[name]).toEqual(bindings as never);
		}
	});
});

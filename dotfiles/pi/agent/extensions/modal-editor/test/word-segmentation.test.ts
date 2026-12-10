import { describe, expect, test } from "bun:test";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Cnws, WordCache } from "../word-segmentation";
import { wordBackward, wordForward } from "../motion";
import { ModalController } from "../controller";
import { loadKeymap } from "../config";
import { applyMotion } from "../../transcript/motions";

const delay = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));
async function until(condition: () => boolean): Promise<void> {
	for (let i = 0; i < 50 && !condition(); i++) await delay(10);
	expect(condition()).toBe(true);
}

async function fakeHelper(body: string, run: (path: string) => Promise<void>) {
	const dir = mkdtempSync(join(tmpdir(), "cnws-test-"));
	const path = join(dir, "helper");
	writeFileSync(path, "#!/bin/sh\n" + body, { mode: 0o700 });
	try { await run(path); } finally { rmSync(dir, { recursive: true, force: true }); }
}

const real = process.env.TEST_CNWS_OFFSETS;
const shared = new URL("../../../../../../tests/scrollback/word-segmentation.json", import.meta.url);

describe("cnws offsets", () => {
	test.skipIf(!real)("matches the shared fixtures across warm requests", async () => {
		const samples = JSON.parse(readFileSync(shared, "utf8")) as {text: string; cuts: number[]}[];
		const helper = new Cnws(real);
		try {
			for (const {text, cuts} of samples) {
				const cols = cuts.map((byte) => Buffer.from(text).subarray(0, byte).toString("utf8").length);
				const actual = await helper.segment(text);
				expect(actual).toEqual(cols);
				if (text === "中文分词" || text === "𠮷中文") {
					const view = {lines: [text], row: 0, col: 0, wordCuts: () => actual};
					expect(wordForward(view)).toEqual({row: 0, col: cols[0]});
					expect(wordBackward({...view, col: text.length - 1})).toEqual({row: 0, col: cols[0]});
				}
			}
		} finally { await helper.stop(); }
	});

	test("reuses one helper and reaps it on stop", async () => {
		await fakeHelper('echo $$ > "$0.pid"\nprintf "cnws-offsets-v1\\n"\nwhile IFS= read -r word; do printf "0 6 12\\n"; done\n', async (path) => {
			const helper = new Cnws(path);
			let pid = 0;
			try {
				expect(await helper.segment("中文分词")).toEqual([2]);
				pid = Number(readFileSync(path + ".pid", "utf8"));
				expect(await helper.segment("中文分词")).toEqual([2]);
				expect(Number(readFileSync(path + ".pid", "utf8"))).toBe(pid);
				process.kill(pid, 0);
			} finally { await helper.stop(); }
			expect(() => process.kill(pid, 0)).toThrow();
		});
	});

	for (const [name, body] of [
		["startup timeout", "read x"],
		["bad banner", "printf 'wrong\\n'; read x"],
		["reply timeout", "printf 'cnws-offsets-v1\\n'; read x; read y"],
		["EOF before reply", "printf 'cnws-offsets-v1\\n'; read x"],
		["mid-scalar offset", "printf 'cnws-offsets-v1\\n'; read x; printf '0 2 12\\n'"],
		["extra frame", "printf 'cnws-offsets-v1\\n'; read x; printf '0 6 12\\n0 6 12\\n'"],
	]) {
		test(`returns fallback for ${name}`, async () => {
			await fakeHelper(body!, async (path) => {
				const helper = new Cnws(path, 130, 70);
				try { expect(await helper.segment("中文分词")).toBeUndefined(); }
				finally { await helper.stop(); }
			});
		});
	}

	test("does not start a process for empty, non-Han, or oversized input", async () => {
		await fakeHelper('touch "$0.started"', async (path) => {
			const helper = new Cnws(path);
			try {
				for (const line of ["", "ASCII 👩‍💻", "文".repeat(1366)]) expect(await helper.segment(line)).toBeUndefined();
				expect(() => readFileSync(path + ".started")).toThrow();
			} finally { await helper.stop(); }
		});
	});
});

test("edits invalidate same-length and late replies; repeat comes from cache", async () => {
	let calls = 0;
	let finish!: (cuts: number[]) => void;
	const cache = new WordCache({ segment: async () => {
		if (++calls > 1) return [1];
		return new Promise<number[]>((resolve) => { finish = resolve; });
	} });
	try {
		cache.prefetch(["中文分词"], 0);
		await until(() => calls === 1);
		cache.prefetch(["文字测试"], 0);
		finish([2]);
		expect(cache.get(0, "中文分词")).toBeUndefined();
		await until(() => cache.get(0, "文字测试") !== undefined);
		for (let i = 0; i < 3; i++) {
			cache.prefetch(["文字测试"], 0);
			expect(cache.get(0, "文字测试")).toEqual([1]);
		}
		expect(cache.get(0, "测试文字")).toBeUndefined();
		expect(calls).toBe(2);
	} finally { cache.clear(); }
});

test("pi motion preserves its selection anchor and transcript clips to a grapheme", () => {
	const view = { lines: ["中文分词"], row: 0, col: 0, wordCuts: () => [2] };
	const controller = new ModalController(loadKeymap);
	// keyd's selection layer sends C-S-<right> for M-L; the Han word cut applies to it.
	const selected = controller.handle("C-S-<right>", view);
	expect(selected).toMatchObject({kind: "view", view: {row: 0, col: 2}, anchor: {row: 0, col: 0}});
	if (selected.kind !== "view") throw new Error("expected motion");
	// The returned view is a position; the editor supplies the word lookup on every key.
	expect(controller.handle("M-L", {...view, col: selected.view.col}, selected.anchor)).toMatchObject({
		view: {row: 0, col: 4}, anchor: {row: 0, col: 0},
	});
	expect(wordBackward({...view, col: 4})).toEqual({row: 0, col: 2});
	expect(wordForward({lines: ["a𠮷︀"], row: 0, col: 0, wordCuts: () => [1,3]})).toEqual({row: 0, col: 1});
	expect(applyMotion("word-forward", ["中文𠮷︀"], {row: 0, col: 2})).toEqual({row: 0, col: 2});
});

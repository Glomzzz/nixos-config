import { spawn, type ChildProcessByStdio } from "node:child_process";
import type { Readable, Writable } from "node:stream";
import { createHash } from "node:crypto";
import { graphemeStarts } from "./selection";

const MAX_BYTES = 4096;
const MAX_REPLY = MAX_BYTES * 6;
const READY = "cnws-offsets-v1";
const HAS_HAN = /\p{Unified_Ideograph}/u;
const hanRuns = () => /\p{Unified_Ideograph}+/gu;

function offsets(frame: string, run: string): number[] {
	if (!/^0(?: [1-9][0-9]{0,3})+$/.test(frame)) throw new Error("invalid offsets");
	const values = frame.split(" ").map(Number);
	let size = 0;
	const cuts = new Set([0]);
	for (const scalar of run) {
		size += Buffer.byteLength(scalar);
		cuts.add(size);
	}
	if (values.at(-1) !== size || values.some((n, i) => !cuts.has(n) || (i > 0 && n <= values[i - 1]!))) {
		throw new Error("invalid offsets");
	}
	return values;
}

type Pending = { finish: (frame?: string) => void };

/** One serial helper for all pi views. Errors expose no text or helper output. */
export class Cnws {
	private proc?: ChildProcessByStdio<Writable, Readable, null>;
	private closed?: Promise<void>;
	private pending?: Pending;
	private busy = false;
	private retryAfter = 0;

	constructor(private readonly executable = "cnws-offsets", private readonly bootMs = 2000, private readonly replyMs = 100) {}

	async stop(): Promise<void> {
		const closed = this.closed;
		this.reset();
		await closed;
		this.retryAfter = 0;
	}

	private reset(): void {
		this.pending?.finish();
		const child = this.proc;
		this.proc = undefined;
		if (child) {
			child.stdin.destroy();
			child.stdout.destroy();
			child.kill("SIGKILL");
		}
	}

	private frame(ms: number): Promise<string | undefined> {
		return new Promise((resolve) => {
			const finish = (value?: string) => {
				clearTimeout(timer);
				this.pending = undefined;
				resolve(value);
			};
			const timer = setTimeout(() => finish(), ms);
			this.pending = { finish };
		});
	}

	private async start(): Promise<boolean> {
		if (this.proc) return true;
		if (this.closed) return false;
		// Never surface the helper's stderr or include it in errors.
		const child = spawn(this.executable, [], { stdio: ["pipe", "pipe", "ignore"] });
		this.proc = child;
		let data = "";
		child.stdout.setEncoding("latin1");
		child.stdout.on("data", (chunk: string) => {
			if (this.proc !== child) return;
			if (!this.pending || data.length + chunk.length > MAX_REPLY) return this.reset();
			data += chunk;
			const nl = data.indexOf("\n");
			if (nl < 0) return;
			if (nl !== data.length - 1) return this.reset();
			const line = data.slice(0, -1);
			data = "";
			this.pending.finish(line);
		});
		const failed = () => { if (this.proc === child) this.reset(); };
		child.on("error", failed);
		child.stdin.on("error", failed);
		child.stdout.on("error", failed);
		this.closed = new Promise((done) => {
			child.once("close", () => {
				failed();
				this.closed = undefined;
				done();
			});
		});
		return (await this.frame(this.bootMs)) === READY && this.proc === child;
	}

	/** Additional UTF-16 word cuts, not including unsafe grapheme boundaries. */
	async segment(line: string): Promise<number[] | undefined> {
		if (this.busy || Date.now() < this.retryAfter || !eligible(line)) return undefined;
		this.busy = true;
		try {
			if (!(await this.start())) throw new Error("unavailable segmenter");
			const child = this.proc!;
			const cuts = new Set<number>();
			const allowed = new Set([...graphemeStarts(line), line.length]);
			// Cap total time as well as each reply (an alternating-script line has many runs).
			const deadline = performance.now() + this.replyMs;
			for (const match of line.matchAll(hanRuns())) {
				const left = deadline - performance.now();
				if (left <= 0 || this.proc !== child) throw new Error("unavailable segmenter");
				const reply = this.frame(left);
				const run = match[0];
				child.stdin.write(run + "\n");
				const value = await reply;
				if (value === undefined) throw new Error("unavailable segmenter");
				const at = match.index;
				const cols = new Map([[0, at]]);
				let bytes = 0;
				let col = at;
				for (const scalar of run) {
					bytes += Buffer.byteLength(scalar);
					col += scalar.length;
					cols.set(bytes, col);
				}
				for (const byte of offsets(value, run)) {
					const col = cols.get(byte)!;
					if (col > 0 && col < line.length && allowed.has(col)) cuts.add(col);
				}
			}
			return [...cuts].sort((a, b) => a - b);
		} catch {
			this.reset();
			this.retryAfter = Date.now() + 500;
			return undefined;
		} finally {
			this.busy = false;
		}
	}
}

function eligible(line: string): boolean {
	return line.length <= MAX_BYTES && Buffer.byteLength(line) <= MAX_BYTES && HAS_HAN.test(line);
}

function revision(line: string): string {
	return createHash("sha256").update(line, "utf16le").digest("hex");
}

type Entry = { revision: string; cuts: number[] };

// Pi can load the prompt and transcript with separate module caches.
// Keep the helper on this process only, not in either extension instance.
const helperKey = Symbol.for("nixos-config.motion.cnws-v1");
const processScope = globalThis as typeof globalThis & { [helperKey]?: Cnws };
export const cnws = (processScope[helperKey] ??= new Cnws());

/** Per-view cache: hashes and offsets only. A new observation supersedes pending work. */
export class WordCache {
	private entries = new Map<number, Entry>();
	private timer?: ReturnType<typeof setTimeout>;
	private generation = 0;
	private observed?: string;
	private inflight?: number;
	private retryAfter = 0;

	constructor(private readonly helper: Pick<Cnws, "segment"> = cnws) {}

	get(row: number, text: string): readonly number[] | undefined {
		const entry = this.entries.get(row);
		return entry && eligible(text) && entry.revision === revision(text) ? entry.cuts : undefined;
	}

	prefetch(lines: readonly string[], row: number): void {
		const work = [row, row + 1, row - 1].flatMap((index) => {
			const text = lines[index];
			return text !== undefined && eligible(text) ? [{ row: index, text, revision: revision(text) }] : [];
		});
		const fingerprint = work.map((item) => `${item.row}:${item.revision}`).join(",");
		if (fingerprint === this.observed && (this.timer || this.inflight === this.generation || Date.now() < this.retryAfter)) return;
		const missing = work.filter((item) => {
			const old = this.entries.get(item.row);
			return old?.revision !== item.revision;
		});
		if (fingerprint === this.observed && missing.length === 0) return;
		this.observed = fingerprint;
		const generation = ++this.generation;
		clearTimeout(this.timer);
		this.timer = undefined;
		if (missing.length === 0) return;
		this.timer = setTimeout(async () => {
			this.timer = undefined;
			this.inflight = generation;
			try {
				for (const item of missing) {
					if (generation !== this.generation) return;
					const cuts = await this.helper.segment(item.text);
					if (generation !== this.generation) return;
					if (cuts === undefined) { this.retryAfter = Date.now() + 500; return; }
					this.entries.delete(item.row);
					this.entries.set(item.row, { revision: item.revision, cuts });
					if (this.entries.size > 64) this.entries.delete(this.entries.keys().next().value!);
				}
			} finally {
				if (this.inflight === generation) this.inflight = undefined;
			}
		}, 25);
	}

	clear(): void {
		++this.generation;
		clearTimeout(this.timer);
		this.timer = undefined;
		this.observed = undefined;
		this.inflight = undefined;
		this.retryAfter = 0;
		this.entries.clear();
	}
}

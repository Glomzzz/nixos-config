// bun test dotfiles/pi/agent/extensions/cyber-policy-wrapup/test/wrapup.test.ts
import { expect, test } from "bun:test";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

const extension = join(import.meta.dir, "../index.ts");
const template = join(import.meta.dir, "../../../../../shared/models.json.tmpl");
const provider = "sub2api-openai";
const model = "gpt-6.3-astra";
const cyberErrorMessage =
	"cyber_policy: This content was flagged for possible cybersecurity risk. If this seems wrong, try rephrasing your request. If you’re doing authorized security work that requires more cyber permissive safeguards, apply for Daybreak access via https://platform.openai.com/settings/organization/status-and-access before retrying.";

function sse(events: { type: string; [field: string]: unknown }[]) {
	return new Response(
		events.map((e) => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join(""),
		{ headers: { "content-type": "text/event-stream" } },
	);
}

async function runScenario(opts: {
	errorMode: "cyber" | "other" | "ok";
	registerWrapup: boolean;
	keep?: string;
	cooldownMs?: string;
	twoTurns?: boolean;
}) {
	const dir = await mkdtemp(join(tmpdir(), "pi-cyber-wrapup-"));
	const logFile = join(dir, "wrapup-calls.jsonl");
	const stubWrapup = join(dir, "stub-wrapup.ts");
	const requestCountFile = join(dir, "requests.txt");
	let requestCount = 0;

	if (opts.registerWrapup) {
		await writeFile(
			stubWrapup,
			`import { appendFileSync } from "node:fs";
export default function (pi) {
	pi.registerCommand("ctx-wrapup", {
		description: "stub",
		handler: async (args) => {
			appendFileSync(${JSON.stringify(logFile)}, JSON.stringify({ args }) + "\\n");
		},
	});
}
`,
		);
	}

	const server = Bun.serve({
		hostname: "127.0.0.1",
		port: 0,
		async fetch(req) {
			requestCount++;
			const body = await req.json() as { input?: unknown };
			await writeFile(requestCountFile, `${requestCount}\n${JSON.stringify(body.input ?? [])}`);
			if (opts.errorMode === "cyber") {
				return sse([
					{
						type: "response.failed",
						response: {
							id: `resp_cyber_${requestCount}`,
							error: { code: "cyber_policy", message: cyberErrorMessage },
						},
					},
				]);
			}
			if (opts.errorMode === "other") {
				return Response.json({ error: { message: "bad request" } }, { status: 400 });
			}
			const item = {
				type: "message",
				role: "assistant",
				id: "msg_1",
				content: [{ type: "output_text", text: "ok" }],
			};
			return sse([
				{ type: "response.output_item.added", output_index: 0, item: { ...item, content: [] } },
				{ type: "response.output_text.delta", output_index: 0, delta: "ok" },
				{ type: "response.completed", response: { status: "completed", output: [item] } },
			]);
		},
	});

	try {
		const { providers } = await Bun.file(template).json();
		await writeFile(
			join(dir, "models.json"),
			JSON.stringify({
				providers: {
					[provider]: {
						...providers[provider],
						baseUrl: `${server.url.origin}/v1`,
						apiKey: "$PI_TEST_KEY",
					},
				},
			}),
		);
		await writeFile(join(dir, "settings.json"), JSON.stringify({ retry: { enabled: false } }));

		const extArgs = opts.registerWrapup ? ["-e", extension, "-e", stubWrapup] : ["-e", extension];
		const baseEnv: Record<string, string> = {
			HOME: dir,
			PATH: process.env.PATH ?? "",
			PI_TEST_KEY: "test",
		};
		if (opts.keep) baseEnv.PI_CYBER_WRAPUP_KEEP = opts.keep;
		if (opts.cooldownMs) baseEnv.PI_CYBER_WRAPUP_COOLDOWN_MS = opts.cooldownMs;

		const runOnce = async (sessionArgs: string[]) => {
			const proc = Bun.spawn(
				[
					"pi",
					"--agent-dir",
					dir,
					"--no-extensions",
					"--no-mcp",
					"--no-skills",
					"--no-context-files",
					"--no-tools",
					...extArgs,
					...sessionArgs,
					"--model",
					`${provider}/${model}`,
					"-p",
					"test prompt",
				],
				{ cwd: dir, env: baseEnv, stdout: "pipe", stderr: "pipe", timeout: 15000 },
			);
			const [code, stdout, stderr] = await Promise.all([
				proc.exited,
				new Response(proc.stdout).text(),
				new Response(proc.stderr).text(),
			]);
			return { code, stdout, stderr };
		};

		const sessionDir = join(dir, "sessions");
		const first = await runOnce(["--session-dir", sessionDir]);
		const wrapupRaw = await readFile(logFile, "utf8").catch(() => "");
		const wrapupCalls = wrapupRaw
			.trim()
			.split("\n")
			.filter(Boolean)
			.map((line) => JSON.parse(line) as { args: string });
		const lastReq = await readFile(requestCountFile, "utf8").catch(() => "");
		return { first, wrapupCalls, requestCount, lastReq };
	} finally {
		server.stop(true);
		await rm(dir, { recursive: true, force: true });
	}
}

test("triggers /ctx-wrapup 1 once on cyber_policy without resending prompt", async () => {
	const result = await runScenario({ errorMode: "cyber", registerWrapup: true });
	expect(result.wrapupCalls, result.first.stderr).toEqual([{ args: "1" }]);
	expect(result.requestCount, result.first.stderr).toBe(1);
});

test("respects PI_CYBER_WRAPUP_KEEP override", async () => {
	const result = await runScenario({ errorMode: "cyber", registerWrapup: true, keep: "4" });
	expect(result.wrapupCalls, result.first.stderr).toEqual([{ args: "4" }]);
	expect(result.requestCount, result.first.stderr).toBe(1);
});

test("does not trigger on non-cyber errors", async () => {
	const result = await runScenario({ errorMode: "other", registerWrapup: true });
	expect(result.wrapupCalls, result.first.stderr).toEqual([]);
	expect(result.requestCount, result.first.stderr).toBe(1);
});

test("does not trigger on successful turns", async () => {
	const result = await runScenario({ errorMode: "ok", registerWrapup: true });
	expect(result.wrapupCalls, result.first.stderr).toEqual([]);
	expect(result.first.stdout.trim(), result.first.stderr).toBe("ok");
});

test("does not leak /ctx-wrapup to LLM when Magic Context command is absent", async () => {
	const result = await runScenario({ errorMode: "cyber", registerWrapup: false });
	expect(result.wrapupCalls, result.first.stderr).toEqual([]);
	expect(result.requestCount, result.first.stderr).toBe(1);
	expect(result.lastReq).not.toContain("/ctx-wrapup");
});

test("enforces cooldown, deduplication, pending-message dispatch, and abort skip", async () => {
	const { default: register } = await import("../index.ts");
	const origCooldown = process.env.PI_CYBER_WRAPUP_COOLDOWN_MS;
	const origKeep = process.env.PI_CYBER_WRAPUP_KEEP;
	process.env.PI_CYBER_WRAPUP_COOLDOWN_MS = "60000";
	process.env.PI_CYBER_WRAPUP_KEEP = "2";
	try {
		const handlers = new Map<string, (event: unknown, ctx: unknown) => void>();
		const sent: string[] = [];
		const notes: string[] = [];
		const api = {
			on(event: string, handler: (event: unknown, ctx: unknown) => void) {
				handlers.set(event, handler);
			},
			getCommands: () => [{ name: "ctx-wrapup" }],
			sendUserMessage(content: string) {
				sent.push(content);
			},
		};
		let hasPending = false;
		const ctx = {
			sessionManager: { getSessionId: () => "sess-1" },
			hasPendingMessages: () => hasPending,
			hasUI: true,
			ui: { notify: (msg: string) => notes.push(msg) },
		};
		register(api as never);

		const agentEnd = handlers.get("agent_end")!;
		const agentSettled = handlers.get("agent_settled")!;

		// Aborted run clears pending wrapup without triggering
		agentEnd({ messages: [{ role: "assistant", stopReason: "error", responseId: "r0", errorMessage: cyberErrorMessage }] }, ctx);
		agentSettled({ aborted: true }, ctx);
		expect(sent).toEqual([]);

		// Normal cyber_policy dispatches on agent_settled and deduplicates repeat error key
		agentEnd({ messages: [{ role: "assistant", stopReason: "error", responseId: "r1", errorMessage: cyberErrorMessage }] }, ctx);
		agentSettled({ aborted: false }, ctx);
		agentEnd({ messages: [{ role: "assistant", stopReason: "error", responseId: "r1", errorMessage: cyberErrorMessage }] }, ctx);
		agentSettled({ aborted: false }, ctx);
		expect(sent).toEqual(["/ctx-wrapup 2"]);

		// Distinct error within cooldown is suppressed (with warning note)
		hasPending = true;
		agentEnd({ messages: [{ role: "assistant", stopReason: "error", responseId: "r2", errorMessage: cyberErrorMessage }] }, ctx);
		expect(sent).toEqual(["/ctx-wrapup 2"]);
		expect(notes.some((n) => n.includes("冷却期"))).toBe(true);

		// Different session with pending queued message triggers immediately during agent_end
		const ctx2 = { ...ctx, sessionManager: { getSessionId: () => "sess-2" } };
		agentEnd({ messages: [{ role: "assistant", stopReason: "error", responseId: "r3", errorMessage: cyberErrorMessage }] }, ctx2);
		expect(sent).toEqual(["/ctx-wrapup 2", "/ctx-wrapup 2"]);
	} finally {
		if (origCooldown === undefined) delete process.env.PI_CYBER_WRAPUP_COOLDOWN_MS;
		else process.env.PI_CYBER_WRAPUP_COOLDOWN_MS = origCooldown;
		if (origKeep === undefined) delete process.env.PI_CYBER_WRAPUP_KEEP;
		else process.env.PI_CYBER_WRAPUP_KEEP = origKeep;
	}
});

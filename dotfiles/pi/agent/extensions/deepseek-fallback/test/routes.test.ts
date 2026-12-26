// bun test dotfiles/pi/agent/extensions/deepseek-fallback/test/routes.test.ts
import { expect, test } from "bun:test";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

const flash = "deepseek-v4.1-flash";
const go = "sub2api-opencode-go";
const mini = "sub2api-minimax";
const extension = join(import.meta.dir, "../index.ts");
const pcc = join(import.meta.dir, "../../../npm/node_modules/@howaboua/pi-codex-conversion/dist/index.js");
const template = join(import.meta.dir, "../../../../../shared/models.json.tmpl");

function sse(events: { type: string; [field: string]: unknown }[]) {
	return new Response(events.map(e => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join(""), {
		headers: { "content-type": "text/event-stream" },
	});
}

// Exercise the actual Pi loader and both HTTP clients, without the user's config or credentials.
for (const [status, message, fallback, withPcc = false] of [
	[429, "GoUsageLimitError: Monthly usage limit reached", true],
	[429, "PCC developer messages", true, true],
	[503, "service unavailable", true],
	[400, "invalid request", false],
	[200, "success", false],
	[200, "early failure", true],
	[200, "partial failure", false],
] as const) {
	test(`OpenCode Go ${status}: ${message}`, async () => {
		const dir = await mkdtemp(join(tmpdir(), "pi-flash-"));
		const requests: string[] = [];
		const toolArgs = withPcc ? ["-e", pcc] : ["--no-tools"];
		const payloads: string[] = [];
		const server = Bun.serve({
			hostname: "127.0.0.1", port: 0,
			async fetch(req) {
				const path = new URL(req.url).pathname;
				const body = await req.json() as { model: string };
				if (withPcc) payloads.push(JSON.stringify(body));
				const correctAuth = path === "/v1/responses"
					? req.headers.get("authorization") === "Bearer primary"
					: req.headers.get("x-api-key") === "backup" && !req.headers.has("authorization");
				requests.push(body.model === flash && correctAuth ? path : "unexpected request");
				if (path === "/v1/responses") {
					if (status !== 200) return Response.json({ error: { message } }, { status });
					const item = { type: "message", role: "assistant", id: "msg_1", content: [{ type: "output_text", text: "primary" }] };
					const failed = { type: "response.failed", response: { error: { code: "server_error", message: "overloaded" } } };
					if (message === "early failure") return sse([failed]);
					return sse([
						{ type: "response.output_item.added", output_index: 0, item: { ...item, content: [] } },
						{ type: "response.output_text.delta", output_index: 0, delta: "primary" },
						message === "success" ? { type: "response.completed", response: { status: "completed", output: [item] } } : failed,
					]);
				}
				return sse([
					{ type: "message_start", message: { id: "msg_1", role: "assistant", model: flash, content: [], usage: { input_tokens: 1, output_tokens: 0 } } },
					{ type: "content_block_start", index: 0, content_block: { type: "text", text: "" } },
					{ type: "content_block_delta", index: 0, delta: { type: "text_delta", text: "recovered" } },
					{ type: "content_block_stop", index: 0 },
					{ type: "message_delta", delta: { stop_reason: "end_turn" }, usage: { output_tokens: 1 } },
					{ type: "message_stop" },
				]);
			},
		});
		try {
			const { providers } = await Bun.file(template).json();
			const base = server.url.origin;
			await Bun.write(join(dir, "models.json"), JSON.stringify({ providers: {
				[go]: { ...providers[go], baseUrl: `${base}/v1`, apiKey: "$PI_TEST_GO" },
				[mini]: { ...providers[mini], baseUrl: base, apiKey: "$PI_TEST_MINI" },
			} }));
			await Bun.write(join(dir, "settings.json"), JSON.stringify({ retry: { enabled: false } }));
			const proc = Bun.spawn(["pi", "--agent-dir", dir, "--no-session", "--no-extensions", "--no-mcp",
				"--no-skills", "--no-context-files", "-e", extension, ...toolArgs, "--model", `${go}/${flash}`, "-p", "test"], {
				cwd: dir, env: { HOME: dir, PATH: process.env.PATH, PI_TEST_GO: "primary", PI_TEST_MINI: "backup" },
				stdout: "pipe", stderr: "pipe", timeout: 15000,
			});
			const [code, stdout, stderr] = await Promise.all([proc.exited, new Response(proc.stdout).text(), new Response(proc.stderr).text()]);
			expect(requests, stderr).toEqual(fallback ? ["/v1/responses", "/v1/messages"] : ["/v1/responses"]);
			expect(code === 0, stderr).toBe(fallback || message === "success");
			if (message === "success") expect(stdout.trim()).toBe("primary");
			if (fallback) expect(stdout.trim()).toBe("recovered");
			if (withPcc) {
				expect(payloads[0], stderr).toContain('"role":"developer"');
				expect(payloads[1]).toContain("<current_time_reminder>");
				expect(payloads[1]).toContain('"text":"test"');
				expect(payloads.join("")).not.toContain("<pi-codex-developer-carrier:");
			}
		} finally {
			server.stop(true);
			await rm(dir, { recursive: true, force: true });
		}
	}, 20000);
}

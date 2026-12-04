import { expect, test } from "bun:test";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

// Runs the selection keys in fish in a pseudo-terminal (needs fish and python3 on PATH).
const here = dirname(fileURLToPath(import.meta.url));

test("fish selection keys: Shift, C-g, C-c, C-x, C-v and a new prompt", async () => {
	const proc = Bun.spawn(["python3", join(here, "selection-pty.py")], { stdout: "pipe", stderr: "pipe" });
	const [out, err] = await Promise.all([new Response(proc.stdout).text(), new Response(proc.stderr).text()]);
	const code = await proc.exited;
	expect(code, out + err).toBe(0);
}, 240_000);

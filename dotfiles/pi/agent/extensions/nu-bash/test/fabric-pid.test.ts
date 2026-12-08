import { expect, test } from "bun:test";
import { mkdtemp, mkdir, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { guardOperations } from "../operations";

const operations = guardOperations({
	async exec(command, cwd, { onData }) {
		const nu = process.env.PI_NU_PATH || Bun.which("nu");
		if (!nu) throw new Error("Nushell is required for the nu-bash regression tests");
		const result = Bun.spawnSync([nu, "-c", command], { cwd, timeout: 3000 });
		onData(result.stdout);
		onData(result.stderr);
		return { exitCode: result.exitCode };
	},
}, true);

function fabricCommand(pidPath: string, command: string): string {
	const quoted = `'${pidPath.replaceAll("'", "'\\''")}'`;
	return String.raw`printf '%s\n' "$(cat /proc/$$/winpid 2>/dev/null || printf '%s' "$$")" > ` +
		`${quoted}\n${command}`;
}

async function run(command: string) {
	const output: Buffer[] = [];
	const result = await operations.exec(command, process.cwd(), { onData: (data) => output.push(data), timeout: 3 });
	return { ...result, output: Buffer.concat(output).toString() };
}

test("Fabric writes the actual Nu PID without leaking the prelude into output", async () => {
	const root = await mkdtemp(join(tmpdir(), "nu-bash '# "));
	try {
		const dir = join(root, "pi-fabric-shell-Abc123");
		await mkdir(dir);
		const pidPath = join(dir, "child.pid");
		const result = await run(fabricCommand(pidPath, "print $nu.pid; [1 2 3] | math sum"));
		const pid = await readFile(pidPath, "utf8");
		expect(Number(pid)).toBeGreaterThan(1);
		expect(result).toEqual({ exitCode: 0, output: `${pid}\n6\n` });
	} finally {
		await rm(root, { force: true, recursive: true });
	}
});

test("the guard still checks the first line of the caller's command", async () => {
	const pidPath = join(tmpdir(), "pi-fabric-shell-Abc123", "child.pid");
	await expect(run(fabricCommand(pidPath, "export FLAG=1\nprint 'ok'"))).rejects.toThrow("export is bash");
});

test("non-tracked commands retain their literal output and exit status", async () => {
	await expect(run('print "child.pid"; exit 7')).resolves.toEqual({ exitCode: 7, output: "child.pid\n" });
});

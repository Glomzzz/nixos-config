import { expect, test } from "bun:test";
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
});

async function run(command: string) {
	const output: Buffer[] = [];
	const result = await operations.exec(command, process.cwd(), { onData: (data) => output.push(data), timeout: 3 });
	return { ...result, output: Buffer.concat(output).toString() };
}

test("structured results are printed as NUON", async () => {
	await expect(run("{a: 1, b: [1 2]}")).resolves.toEqual({ exitCode: 0, output: "{a: 1, b: [1, 2]}\n" });
});

test("plain strings are printed without NUON quotes", async () => {
	await expect(run('"hello"')).resolves.toEqual({ exitCode: 0, output: "hello\n" });
});

test("| table still renders a table", async () => {
	const { output } = await run("{a: 1} | table");
	expect(output).toContain("│ a │ 1 │");
});

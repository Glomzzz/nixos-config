import { basename, dirname, isAbsolute } from "node:path";
import type { BashOperations } from "@earendil-works/pi-coding-agent";

// Bash forms that nushell rejects with a confusing parser error, or runs with a different meaning.
const BASH_ONLY_FORMS: { pattern: RegExp; problem: string; fix: string }[] = [
	{
		pattern: /(^|\s)(&|[12])>/m,
		problem: "2>, 1> and &> are bash redirections",
		fix: "Use err> and out> instead, for example ^cmd err> /dev/null",
	},
	{
		pattern: />&/,
		problem: ">& is bash file descriptor duplication",
		fix: "Use o+e>| to combine stdout and stderr",
	},
	{
		pattern: /&&|\|\|/,
		problem: "&& and || are bash chaining",
		fix: "Use ; to sequence commands, and and or for conditions",
	},
	{
		pattern: /^\s*export\s/m,
		problem: "export is bash",
		fix: "Use $env.NAME = value, or with-env {NAME: value} { ... }",
	},
	{
		pattern: /^\s*[A-Za-z_][A-Za-z0-9_]*=\S/m,
		problem: "a VAR=value prefix is bash, and nushell ignores it silently",
		fix: "Use with-env {NAME: value} { ... }",
	},
	{
		pattern: /\$\(/,
		problem: "$(...) is bash command substitution",
		fix: "Use (...) instead",
	},
];

/** The bash-only problem in a command, or undefined. Quoted text is ignored, so grep "2>&1" still works. */
function bashOnlyProblem(command: string): string | undefined {
	const code = command.replace(/"(?:\\.|[^"\\])*"|'[^']*'/g, '""');
	const hit = BASH_ONLY_FORMS.find(({ pattern }) => pattern.test(code));
	return hit ? `Bash syntax is not nushell: ${hit.problem}. ${hit.fix}.` : undefined;
}

// pi-fabric's trackShellOperations prepends this before calling wrapOperations' exec.
// Match the exact wrapper so a different runner or a future native Nu wrapper passes through.
const FABRIC_PID_PREFIX = String.raw`printf '%s\n' "$(cat /proc/$$/winpid 2>/dev/null || printf '%s' "$$")" > `;
const FABRIC_PID_PATH = /^'((?:[^']|'\\'')*)'\n/;

function splitFabricPidPrelude(source: string): { prelude: string; command: string } | undefined {
	if (!source.startsWith(FABRIC_PID_PREFIX)) return;
	const match = FABRIC_PID_PATH.exec(source.slice(FABRIC_PID_PREFIX.length));
	if (!match) return;
	const pidPath = match[1].replaceAll("'\\''", "'");
	if (!isAbsolute(pidPath) || basename(pidPath) !== "child.pid" ||
		!/^pi-fabric-shell-[A-Za-z0-9]{6}$/.test(basename(dirname(pidPath)))) return;

	// Use a Nu raw string with a delimiter that cannot occur inside the decoded path.
	let hashes = "#";
	while (pidPath.includes(`'${hashes}`)) hashes += "#";
	const literal = `r${hashes}'${pidPath}'${hashes}`;
	return {
		prelude: `$nu.pid out> ${literal}\n`,
		command: source.slice(FABRIC_PID_PREFIX.length + match[0].length),
	};
}

// Structured results print as NUON, which the model can read as data. Plain strings print unchanged, and
// `| table` still renders a table because its result is a string.
const NUON_OUTPUT = `$env.config.hooks.display_output = {|| if ($in | describe) == "string" { $in } else { $in | to nuon }}\n`;

/** Validate the caller's command, then pass the complete script to the original runner. */
export function guardOperations(operations: BashOperations, trackedByFabric = false): BashOperations {
	return {
		exec: (source, cwd, options) => {
			const { prelude, command } = (trackedByFabric ? splitFabricPidPrelude(source) : undefined) ??
				{ prelude: "", command: source };
			const problem = bashOnlyProblem(command);
			if (problem) return Promise.reject(new Error(problem));
			return operations.exec(prelude + NUON_OUTPUT + command, cwd, options);
		},
	};
}

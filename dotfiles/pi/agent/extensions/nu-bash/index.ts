/**
 * nu-bash: replaces pi's bash tool with nushell.
 *
 * The tool keeps the name `bash`, so pi-fabric's write policy, tool allowlists and
 * extensions.bash keep working. Commands run through `nu -c`. The same nushell path is
 * set as the Fabric bash middleware (options.shellPath), so pi.bash keeps background jobs,
 * monitors, timeouts and cancellation on the local shell path.
 *
 * Bash-only forms (2>, &&, export, VAR=value prefixes, $(...)) are rejected before they run.
 * Nushell would otherwise run some of them with a different meaning, or drop them silently.
 * Both the model's bash tool and pi.bash go through the same guard.
 *
 * Before nushell is installed (first deploy) the extension registers nothing and pi's
 * built-in bash stays active. PI_NU_PATH overrides the lookup, for tests.
 */
import { existsSync } from "node:fs";
import { homedir, userInfo } from "node:os";
import { join } from "node:path";
import {
	type BashOperations,
	type ExtensionAPI,
	createBashToolDefinition,
	createLocalBashOperations,
} from "@earendil-works/pi-coding-agent";

const NU_CANDIDATES = [
	`/etc/profiles/per-user/${userInfo().username}/bin/nu`,
	join(homedir(), ".nix-profile", "bin", "nu"),
	"/run/current-system/sw/bin/nu",
];

// Same key as pi-fabric's FABRIC_BASH_MIDDLEWARE, Symbol.for("pi-fabric:bash-middleware:v1").
const FABRIC_BASH_MIDDLEWARE = Symbol.for("pi-fabric:bash-middleware:v1");

const DESCRIPTION =
	"Execute a nushell command (nu) in the current working directory. Returns combined stdout and stderr. Output is truncated to the last 2000 lines or 50KB; full output is saved to a temp file when truncated. Optionally provide a timeout in seconds. The command is nushell, not bash.";

const PROMPT_GUIDELINES = [
	"Use bash for nushell syntax: the command runs in nu, not bash. Example: ls | where size > 1mb | sort-by size.",
	"Use bash with ^ before an external program whose name matches a nushell command, for example ^ls or ^ps.",
	"Use bash out> and err> for redirection, for example ^cmd err> /dev/null; 2>/dev/null and & are not nushell.",
	"Use bash ^cmd | complete to read exit_code, stdout and stderr of an external command; a failing external command otherwise stops the script with an error.",
	"Use bash $env.NAME = value to set a variable and with-env {NAME: value} { ... } for one block; export is not nushell, and a prefix such as VAR=value cmd is silently ignored: use with-env.",
	"Use bash (...) for command substitution, try { ... } catch { ... } for errors, for x in $list { ... } for loops, and ; or and/or to combine commands; && and || are not nushell.",
	"Use bash path exists, glob, and open (json, toml, yaml, csv become tables) instead of test, shell globs and cat for structured files.",
	"Use bash ^bash -c '...' only for a POSIX-only construct, and say so in the reply.",
];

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
export function bashOnlyProblem(command: string): string | undefined {
	const code = command.replace(/"(?:\\.|[^"\\])*"|'[^']*'/g, '""');
	const hit = BASH_ONLY_FORMS.find(({ pattern }) => pattern.test(code));
	return hit ? `Bash syntax is not nushell: ${hit.problem}. ${hit.fix}.` : undefined;
}

/** Rejects bash-only commands before they reach nushell. Both the tool and pi.bash use these operations. */
export function guardOperations(operations: BashOperations): BashOperations {
	return {
		exec: (command, cwd, options) => {
			const problem = bashOnlyProblem(command);
			if (problem) return Promise.reject(new Error(problem));
			return operations.exec(command, cwd, options);
		},
	};
}

function findNushell(): string | undefined {
	const override = process.env.PI_NU_PATH;
	if (override) return override;
	return NU_CANDIDATES.find((path) => existsSync(path));
}

export default function nuBash(pi: ExtensionAPI) {
	const nu = findNushell();
	if (!nu) return;

	const base = createBashToolDefinition(process.cwd(), {
		shellPath: nu,
		operations: guardOperations(createLocalBashOperations({ shellPath: nu })),
	});
	const definition = {
		...base,
		description: DESCRIPTION,
		promptSnippet: "Execute nushell commands (nu) in the working directory",
		promptGuidelines: PROMPT_GUIDELINES,
	};
	// pi-fabric reads this symbol, so pi.bash runs through options.shellPath with the same guard.
	Object.assign(definition, {
		[FABRIC_BASH_MIDDLEWARE]: {
			version: 1,
			options: { shellPath: nu },
			wrapOperations: (local: unknown) => guardOperations(local as BashOperations),
		},
	});
	pi.registerTool(definition);
}

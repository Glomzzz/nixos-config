/**
 * nu-bash: replaces pi's bash tool with nushell.
 *
 * The tool keeps the name `bash`, so pi-fabric's write policy, tool allowlists and
 * extensions.bash keep working. Commands run through `nu -c`. The same nushell path is
 * set as the Fabric bash middleware (options.shellPath), so pi.bash keeps background jobs,
 * monitors, timeouts and cancellation on the local shell path. The middleware translates
 * Fabric's POSIX PID prelude into Nushell before delegating the command.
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
import { guardOperations } from "./operations";

const NU_CANDIDATES = [
	`/etc/profiles/per-user/${userInfo().username}/bin/nu`,
	join(homedir(), ".nix-profile", "bin", "nu"),
	"/run/current-system/sw/bin/nu",
];

// Same key as pi-fabric's FABRIC_BASH_MIDDLEWARE, Symbol.for("pi-fabric:bash-middleware:v1").
const FABRIC_BASH_MIDDLEWARE = Symbol.for("pi-fabric:bash-middleware:v1");

const DESCRIPTION =
	"Execute a nushell command (nu) in the current working directory. Returns combined stdout and stderr. Output is truncated to the last 2000 lines or 50KB; full output is saved to a temp file when truncated. Optionally provide a timeout in seconds. The command is nushell, not bash. Structured results are printed as NUON.";

// The nushell skill from nu_scripts (~/.agents/skills/nushell) covers general nushell. These rules are the ones it
// leaves out or gets wrong for this tool: the code runs directly in nu, the guard in operations.ts rejects bash forms,
// and nushell 0.117 ignores VAR=value prefixes.
const PROMPT_GUIDELINES = [
	"Use bash for nushell, not bash: read the nushell skill before writing nushell, write the code directly without wrapping it in nu -c, and ignore the skill's MCP notes (mcp__nushell__*, the print rule).",
	"Use bash with ^ before an external program whose name matches a nushell command, for example ^ls or ^ps.",
	"Use bash out> and err> for redirection, for example ^cmd err> /dev/null; 2>/dev/null and & are not nushell.",
	"Use bash ^cmd | complete to read exit_code, stdout and stderr of an external command; a failing external command otherwise stops the script with an error.",
	"Use bash $env.NAME = value to set a variable and with-env {NAME: value} { ... } for one block; a VAR=value cmd prefix is silently ignored, and the skill's let does not reach the command either: use with-env.",
	"Avoid ^bash -c: write the same logic in nushell (a loop, do, or an external program run directly). Use it only for a POSIX-only construct with no nushell equivalent, and say so in the reply.",
	"Structured results print as NUON, for example {a: 1} or [[name, type]; [x, file]]; read them as data. Pipe to | table only when a rendered table is wanted.",
];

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
	Object.assign(definition, {
		[FABRIC_BASH_MIDDLEWARE]: {
			version: 1,
			options: { shellPath: nu },
			wrapOperations: (local: BashOperations) => guardOperations(local, true),
		},
	});
	pi.registerTool(definition);
}

import { existsSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { DEFAULTS } from "./defaults";
import { buildKeymap, type Keymap } from "./keymap";

export function agentDir(): string {
	return process.env.PI_CODING_AGENT_DIR ?? join(homedir(), ".pi", "agent");
}

// PI_MODAL_EDITOR_KEYS names the key file; otherwise it is <agent dir>/modal-editor.json.
export function userKeysPath(): string {
	return process.env.PI_MODAL_EDITOR_KEYS ?? join(agentDir(), "modal-editor.json");
}

// Defaults plus the user file.  A broken user file leaves the defaults in place
// and records the error in the keymap's issues.
export function loadKeymap(): Keymap {
	const path = userKeysPath();
	if (!existsSync(path)) return buildKeymap(DEFAULTS);
	try {
		return buildKeymap(DEFAULTS, JSON.parse(readFileSync(path, "utf8")));
	} catch (error) {
		const keymap = buildKeymap(DEFAULTS);
		keymap.issues.push(path + ": " + (error as Error).message);
		return keymap;
	}
}

export interface EditorSettings {
	editorPaddingX: number;
	autocompleteMaxVisible: number;
}

// The layout settings the editor used before this extension: settings.json's
// editorPaddingX and autocompleteMaxVisible.
export function readEditorSettings(): EditorSettings {
	const defaults: EditorSettings = { editorPaddingX: 0, autocompleteMaxVisible: 5 };
	try {
		const raw = JSON.parse(readFileSync(join(agentDir(), "settings.json"), "utf8"));
		return {
			editorPaddingX: typeof raw.editorPaddingX === "number" ? raw.editorPaddingX : defaults.editorPaddingX,
			autocompleteMaxVisible:
				typeof raw.autocompleteMaxVisible === "number" ? raw.autocompleteMaxVisible : defaults.autocompleteMaxVisible,
		};
	} catch {
		return defaults;
	}
}

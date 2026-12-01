import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { loadKeymap, readEditorSettings, userKeysPath } from "./config";
import { ModalEditor, type ModalShared } from "./modal-editor";

// Vim-style modal editing for pi's prompt: Insert (default) and Normal modes.
// Keys come from defaults that mirror dotfiles/motion/keys.json, with overrides
// in modal-editor.json (see README.md).
export default function (pi: ExtensionAPI) {
	const shared: ModalShared = { busy: false, keymap: loadKeymap() };

	pi.on("session_start", (_event, ctx) => {
		shared.busy = false;
		shared.quit = () => ctx.shutdown();
		const settings = readEditorSettings();
		ctx.ui.setEditorComponent(
			(tui, theme, keybindings) =>
				new ModalEditor(tui, theme, keybindings, shared, settings.editorPaddingX, settings.autocompleteMaxVisible),
		);
	});

	// Escape interrupts a running agent, and enters Normal mode otherwise.
	pi.on("agent_start", () => {
		shared.busy = true;
	});
	pi.on("agent_settled", () => {
		shared.busy = false;
	});

	pi.registerCommand("modal-reload", {
		description: "Reload modal editor keys from " + userKeysPath(),
		handler: async (_args, ctx) => {
			shared.keymap = loadKeymap();
			const issues = shared.keymap.issues;
			if (issues.length === 0) ctx.ui.notify("Modal editor keys reloaded", "info");
			else ctx.ui.notify("Modal editor keys: " + issues.join("; "), "warning");
		},
	});
}

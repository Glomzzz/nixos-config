import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { loadKeymap, readEditorSettings, userKeysPath } from "./config";
import { ModalEditor, type ModalShared } from "./modal-editor";
import { cnws, WordCache } from "./word-segmentation";

// pi's prompt editor, with the shared motion keys from dotfiles/motion/keys.json.  Overrides go
// in modal-editor.json (see README.md).  There are no modes.
export default function (pi: ExtensionAPI) {
	const shared: ModalShared = { keymap: loadKeymap() };

	pi.on("session_start", (_event, ctx) => {
		shared.quit = () => ctx.shutdown();
		shared.words = new WordCache();
		const settings = readEditorSettings();
		ctx.ui.setEditorComponent(
			(tui, theme, keybindings) =>
				new ModalEditor(tui, theme, keybindings, shared, settings.editorPaddingX, settings.autocompleteMaxVisible),
		);
	});

	pi.on("session_shutdown", async () => {
		shared.words?.clear();
		await cnws.stop();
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

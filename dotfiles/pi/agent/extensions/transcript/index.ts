// /transcript: a read-only view of the active branch, with Vim motions.
//
// Opens as an overlay in both regular and fullscreen layouts.  Prompt editing is
// untouched: the overlay only captures keys while it is open.  Keys are listed in
// view.ts and motions.ts; the motion keys come from dotfiles/motion/keys.json.
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { loadKeymap } from "../modal-editor/config";
import { TranscriptView, type SessionEntry, type Theme, type TuiLike } from "./view";

export default function (pi: ExtensionAPI) {
	pi.registerCommand("transcript", {
		description: "Read the active transcript with Vim motions",
		handler: async (_args, ctx) => {
			if (ctx.mode !== "tui") {
				ctx.ui.notify("transcript needs the interactive TUI", "error");
				return;
			}
			const entries = ctx.sessionManager.getBranch() as unknown as SessionEntry[];
			const keymap = loadKeymap();
			await ctx.ui.custom<void>(
				(tui, theme, _keybindings, done) =>
					new TranscriptView(tui as unknown as TuiLike, theme as unknown as Theme, entries, () => done(), keymap),
				{
					overlay: true,
					overlayOptions: { anchor: "top-left", width: "100%", maxHeight: "100%" },
				},
			);
		},
	});
}

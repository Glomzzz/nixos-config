// /transcript: a read-only view of the active branch, with Vim motions.
//
// Opens as an overlay in both regular and fullscreen layouts. Prompt editing is
// untouched: the overlay only captures keys while it is open. Message bodies render
// as Markdown with the pi Markdown theme. Keys are listed in view.ts and motions.ts;
// the motion keys come from dotfiles/motion/keys.json.
import { getMarkdownTheme, type ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Markdown } from "@earendil-works/pi-tui";
import { loadKeymap } from "../modal-editor/config";
import { type BodyRenderer, type SessionEntry, TranscriptView, type Theme, type TuiLike } from "./view";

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
			const mdTheme = getMarkdownTheme();
			const renderBody: BodyRenderer = (text, width) => [...new Markdown(text, 0, 0, mdTheme).render(width)];
			await ctx.ui.custom<void>(
				(tui, theme, _keybindings, done) =>
					new TranscriptView(
						tui as unknown as TuiLike,
						theme as unknown as Theme,
						entries,
						() => done(),
						keymap,
						renderBody,
					),
				{
					overlay: true,
					overlayOptions: { anchor: "top-left", width: "100%", maxHeight: "100%" },
				},
			);
		},
	});
}

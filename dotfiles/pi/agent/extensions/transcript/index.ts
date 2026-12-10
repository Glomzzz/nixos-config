// /transcript: a read-only view of the active branch, with Vim motions.
//
// Opens as an overlay in both regular and fullscreen layouts. Prompt editing is
// untouched: the overlay only captures keys while it is open. Message bodies render
// as Markdown with the pi Markdown theme. The keys are the viewer's own, in keymap.ts.
// C-l opens it: the content region key of the motion-key standard (ryzome decision 0024).
import { getMarkdownTheme, type ExtensionAPI, type ExtensionContext } from "@earendil-works/pi-coding-agent";
import { Markdown } from "@earendil-works/pi-tui";
import { buildViewKeymap } from "./keymap";
import { type BodyRenderer, type SessionEntry, TranscriptView, type Theme, type TuiLike } from "./view";

export default function (pi: ExtensionAPI) {
	pi.registerCommand("transcript", {
		description: "Read the active transcript with the shared motion keys",
		handler: async (_args, ctx) => openTranscript(ctx),
	});
	pi.registerShortcut("ctrl+l", {
		description: "Read the transcript (content region)",
		handler: async (ctx) => openTranscript(ctx),
	});
}

async function openTranscript(ctx: ExtensionContext): Promise<void> {
	if (ctx.mode !== "tui") {
		ctx.ui.notify("transcript needs the interactive TUI", "error");
		return;
	}
	const entries = ctx.sessionManager.getBranch() as unknown as SessionEntry[];
	const keymap = buildViewKeymap();
	const mdTheme = getMarkdownTheme();
	const renderBody: BodyRenderer = (text, width) => [...new Markdown(text, 0, 0, mdTheme).render(width)];
	await ctx.ui.custom<void>(
		(tui, theme, _keybindings, done) =>
			new TranscriptView(tui as unknown as TuiLike, theme as unknown as Theme, entries, () => done(), keymap, renderBody),
		{
			overlay: true,
			overlayOptions: { anchor: "top-left", width: "100%", maxHeight: "100%" },
		},
	);
}

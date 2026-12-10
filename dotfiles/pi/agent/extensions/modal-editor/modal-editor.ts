import { copyToClipboard, CustomEditor } from "@earendil-works/pi-coding-agent";
import { ModalController, walkCursor } from "./controller";
import { parseKey } from "./keys";
import { actionFor, type Keymap } from "./keymap";
import type { View } from "./motion";
import type { WordCache } from "./word-segmentation";
import {
	graphemeStarts,
	hasSelection,
	highlightRendered,
	isDeleteInput,
	isTextInput,
	keepsSelection,
	type Pos,
	removeSelection,
	selectedCols,
	selectedText,
} from "./selection";

// State shared by every editor: the keymap, and the quit hook.
export interface ModalShared {
	keymap: Keymap;
	/** Quits pi. The extension sets it at session start, for Ctrl+Q on an empty prompt. */
	quit?: () => void;
	words?: WordCache;
}

type Base = ConstructorParameters<typeof CustomEditor>;

const UP = "\x1b[A";
const DOWN = "\x1b[B";
const LEFT = "\x1b[D";
const RIGHT = "\x1b[C";
const ARROW = { up: UP, down: DOWN, left: LEFT, right: RIGHT } as const;
const TAB = "\t";
const ESC = "\x1b";

// Fields and methods of pi-tui's editor that the selection highlight reads.  pi-tui does not declare
// them public, so they are typed here.
interface Layout {
	lastWidth: number;
	scrollOffset: number;
	renderedVisibleLineCount: number;
	paddingX: number;
	layoutText(width: number): { text: string }[];
	buildVisualLineMap(width: number): { logicalLine: number; startCol: number }[];
}

// The prompt editor.  pi's base editor has no cursor setter, so the cursor is moved with the editor's
// own cursor keys.  M-SPC or a Shift arrow from keyd's selection layer starts a selection, which runs from
// its anchor to the cursor.
export class ModalEditor extends CustomEditor {
	private readonly controller: ModalController;
	private readonly shared: ModalShared;
	private anchor: Pos | null = null;

	constructor(tui: Base[0], theme: Base[1], keybindings: Base[2], shared: ModalShared, paddingX: number, autocompleteMaxVisible: number) {
		super(tui, theme, keybindings, { paddingX, autocompleteMaxVisible, embedWorkingStatus: true });
		this.shared = shared;
		this.controller = new ModalController(() => shared.keymap);
	}

	override handleInput(data: string): void {
		const key = parseKey(data);
		const completion = this.completionInput(key);
		if (completion !== null) {
			super.handleInput(completion);
			return;
		}
		const view: View = { lines: this.getLines(), ...this.cursorPos(), wordCuts: (row, text) => this.shared.words?.get(row, text) };
		const anchor = this.liveAnchor();
		const outcome = this.controller.handle(key, view, anchor);
		switch (outcome.kind) {
			case "none":
				return;
			case "view":
				this.anchor = outcome.anchor;
				this.placeCursor(outcome.view.row, outcome.view.col);
				return;
			case "deselect":
				this.anchor = null;
				return;
			case "keys":
				this.anchor = null;
				for (const input of outcome.data) super.handleInput(input);
				return;
			case "remove":
				this.removeSelectedText();
				return;
			case "copy-line":
				copyToClipboard((this.getLines()[view.row] ?? "") + "\n").catch(() => {});
				return;
			case "cut-line":
				copyToClipboard((this.getLines()[view.row] ?? "") + "\n").catch(() => {});
				this.anchor = null;
				for (const input of outcome.data) super.handleInput(input);
				return;
			case "copy":
				this.copySelection();
				this.anchor = null;
				return;
			case "cut":
				this.copySelection();
				this.removeSelectedText();
				return;
			case "clear":
				this.anchor = null;
				this.setText("");
				return;
			case "quit":
				this.shared.quit?.();
				return;
			case "send":
				break;
		}
		// Text and a paste replace a selection, and Backspace and Delete remove it.  Any other key that is
		// not a motion ends the selection.
		if (this.hasActiveSelection()) {
			if (isDeleteInput(data)) {
				this.removeSelectedText();
				return;
			}
			if (isTextInput(data)) {
				this.removeSelectedText();
				super.handleInput(data);
				return;
			}
		}
		if (!keepsSelection(data)) this.anchor = null;
		super.handleInput(data);
	}

	// The base editor draws the text; the selected cells are marked afterwards, so the cursor's own
	// drawing stays as pi-tui makes it.
	override render(width: number): string[] {
		this.shared.words?.prefetch(this.getLines(), this.cursorPos().row);
		const lines = super.render(width);
		const anchor = this.liveAnchor();
		if (anchor === null) return lines;
		const at = this.cursorPos();
		const text = this.getLines();
		const base = this as unknown as Layout;
		const layout = base.layoutText(base.lastWidth);
		const visual = base.buildVisualLineMap(base.lastWidth);
		const paddingX = Math.min(base.paddingX, Math.max(0, Math.floor((width - 1) / 2)));
		for (let i = 0; i < base.renderedVisibleLineCount; i++) {
			const k = base.scrollOffset + i;
			const shown = layout[k];
			const span = visual[k];
			if (shown === undefined || span === undefined) continue;
			const sel = selectedCols(text, anchor, at, span.logicalLine);
			if (sel === null) continue;
			const selected = graphemeStarts(shown.text).map((start) => {
				const col = span.startCol + start;
				return col >= sel.from && col < sel.to;
			});
			if (selected.includes(true)) lines[1 + i] = highlightRendered(lines[1 + i] ?? "", paddingX, selected);
		}
		return lines;
	}

	// Keys for the candidate list, from the completion state of keys.json. With the list open, Ctrl+N and
	// Ctrl+P move through it, Tab applies the selection, and Ctrl+G closes it. With the list closed, Ctrl+N
	// opens it (sent as Tab, which pi-tui turns into completion), and Ctrl+P moves up as the arrow key does.
	// Returns the input to hand to pi-tui, or null when the key is not a completion key here.
	private completionInput(key: string | null): string | null {
		if (key === null) return null;
		const open = this.isShowingAutocomplete();
		switch (actionFor(this.shared.keymap, "completion", key)) {
			case "completion-next":
				return open ? DOWN : TAB;
			case "completion-previous":
				return UP;
			case "completion-accept":
				return open ? TAB : null;
			case "completion-cancel":
				return open ? ESC : null;
			default:
				return null;
		}
	}

	private cursorPos(): Pos {
		const cursor = this.getCursor();
		return { row: cursor.line, col: cursor.col };
	}

	private hasActiveSelection(): boolean {
		return hasSelection(this.liveAnchor(), this.cursorPos());
	}

	// The anchor, if it still names a place in the text.  Otherwise the selection is gone.
	private liveAnchor(): Pos | null {
		const anchor = this.anchor;
		if (anchor === null) return null;
		const lines = this.getLines();
		if (anchor.row >= lines.length || anchor.col > (lines[anchor.row] ?? "").length) {
			this.anchor = null;
			return null;
		}
		return anchor;
	}

	// Copy the selected text to the system clipboard.  The caller ends the selection.
	private copySelection(): void {
		const anchor = this.liveAnchor();
		if (anchor === null || !hasSelection(anchor, this.cursorPos())) return;
		copyToClipboard(selectedText(this.getLines(), anchor, this.cursorPos())).catch(() => {});
	}

	// Remove the selected text, and leave the cursor where the text was.
	private removeSelectedText(): void {
		const anchor = this.liveAnchor();
		const cursor = this.cursorPos();
		this.anchor = null;
		if (anchor === null || !hasSelection(anchor, cursor)) return;
		const result = removeSelection(this.getLines(), anchor, cursor);
		this.setText(result.lines.join("\n"));
		this.placeCursor(result.at.row, result.at.col);
	}

	// Move the cursor with the editor's own keys.  Up and down stop at the first and last logical
	// lines, so they never reach prompt history.
	private placeCursor(row: number, col: number): void {
		walkCursor(
			{
				cursor: () => this.getCursor(),
				arrow: (key) => super.handleInput(ARROW[key]),
			},
			this.getLines(),
			row,
			col,
		);
	}
}

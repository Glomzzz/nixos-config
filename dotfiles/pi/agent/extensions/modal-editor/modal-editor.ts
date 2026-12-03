import { CustomEditor } from "@earendil-works/pi-coding-agent";
import { ModalController, walkCursor } from "./controller";
import { parseKey } from "./keys";
import type { Keymap } from "./keymap";
import type { View } from "./motion";

// State shared by every editor: the keymap, and the quit hook.
export interface ModalShared {
	keymap: Keymap;
	/** Quits pi. The extension sets it at session start, for Ctrl+Q on an empty prompt. */
	quit?: () => void;
}

type Base = ConstructorParameters<typeof CustomEditor>;

const UP = "\x1b[A";
const DOWN = "\x1b[B";
const LEFT = "\x1b[D";
const RIGHT = "\x1b[C";
const ARROW = { up: UP, down: DOWN, left: LEFT, right: RIGHT } as const;

// The prompt editor.  pi's base editor has no cursor setter, so the cursor is moved with the
// editor's own cursor keys.
export class ModalEditor extends CustomEditor {
	private readonly controller: ModalController;
	private readonly shared: ModalShared;

	constructor(tui: Base[0], theme: Base[1], keybindings: Base[2], shared: ModalShared, paddingX: number, autocompleteMaxVisible: number) {
		super(tui, theme, keybindings, { paddingX, autocompleteMaxVisible, embedWorkingStatus: true });
		this.shared = shared;
		this.controller = new ModalController(() => shared.keymap);
	}

	override handleInput(data: string): void {
		const cursor = this.getCursor();
		const view: View = { lines: this.getLines(), row: cursor.line, col: cursor.col };
		const outcome = this.controller.handle(parseKey(data), view);
		if (outcome.kind === "send") {
			super.handleInput(data);
		} else if (outcome.kind === "view") {
			this.placeCursor(outcome.view.row, outcome.view.col);
		} else if (outcome.kind === "clear") {
			this.setText("");
		} else if (outcome.kind === "quit") {
			this.shared.quit?.();
		}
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

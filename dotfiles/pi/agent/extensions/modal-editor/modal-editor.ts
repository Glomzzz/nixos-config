import { CustomEditor } from "@earendil-works/pi-coding-agent";
import { truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";
import { ModalController } from "./controller";
import { parseKey } from "./keys";
import type { Keymap } from "./keymap";
import type { View } from "./vim";

// State shared by every editor: whether the agent is running, and the keymap.
export interface ModalShared {
	busy: boolean;
	keymap: Keymap;
}

type Base = ConstructorParameters<typeof CustomEditor>;

const UP = "\x1b[A";
const DOWN = "\x1b[B";
const LEFT = "\x1b[D";
const RIGHT = "\x1b[C";

// The prompt editor.  pi's base editor has no cursor setter, so the controller's
// view is written back with setText and the editor's own cursor keys.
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
		const outcome = this.controller.handle(data, parseKey(data), view, this.shared.busy);
		if (outcome.kind === "send") {
			super.handleInput(data);
		} else if (outcome.kind === "view") {
			this.apply(outcome.view, view);
		}
	}

	private apply(next: View, prev: View): void {
		const text = next.lines.join("\n");
		if (text !== prev.lines.join("\n")) this.setText(text);
		this.placeCursor(next.row, next.col);
	}

	// Move the cursor with the editor's own keys.  Up and down stop at the first
	// and last logical lines, so they never reach prompt history.
	private placeCursor(row: number, col: number): void {
		let budget = this.getLines().reduce((sum, line) => sum + line.length + 2, 0) + 16;
		let at = this.getCursor();
		while (at.line > row && budget-- > 0) {
			super.handleInput(UP);
			at = this.getCursor();
		}
		while (at.line < row && budget-- > 0) {
			super.handleInput(DOWN);
			at = this.getCursor();
		}
		while (at.col > 0 && budget-- > 0) {
			super.handleInput(LEFT);
			at = this.getCursor();
		}
		for (let i = 0; i < col && budget-- > 0; i++) super.handleInput(RIGHT);
	}

	override render(width: number): string[] {
		const lines = super.render(width);
		if (lines.length === 0) return lines;
		const label = this.controller.mode === "normal" ? " NORMAL " : " INSERT ";
		const last = lines.length - 1;
		if (visibleWidth(lines[last]!) >= label.length) {
			lines[last] = truncateToWidth(lines[last]!, width - label.length, "") + label;
		}
		return lines;
	}
}

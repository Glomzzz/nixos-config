// Key notation shared with dotfiles/motion/keys.json:
//   h, W, $            a printable character
//   C-d, M-h           Ctrl or Alt with a character
//   C-M-h              Ctrl and Alt with a character
//   C-S-h              Ctrl and Shift with a letter
//   C-M-S-h            Ctrl, Alt and Shift with a letter
//   <left>, C-<left>   a special key, with an optional Ctrl or Alt prefix
//   gg                 a sequence of printable characters

export const SPECIAL_KEYS = ["left", "right", "up", "down", "home", "end", "prior", "next", "escape", "enter", "tab", "backspace", "delete"];

const CSI_KEYS: Record<string, string> = {
	"\x1b[A": "<up>",
	"\x1b[B": "<down>",
	"\x1b[C": "<right>",
	"\x1b[D": "<left>",
	"\x1b[H": "<home>",
	"\x1b[F": "<end>",
	"\x1bOH": "<home>",
	"\x1bOF": "<end>",
	"\x1b[1~": "<home>",
	"\x1b[4~": "<end>",
	"\x1b[3~": "<delete>",
	"\x1b[5~": "<prior>",
	"\x1b[6~": "<next>",
	"\x1b[1;5A": "C-<up>",
	"\x1b[1;5B": "C-<down>",
	"\x1b[1;5C": "C-<right>",
	"\x1b[1;5D": "C-<left>",
};

// Kitty keyboard protocol: ESC [ code ; modifiers u
const CSI_U = /^\x1b\[(\d+)(?::\d*)*(?:;(\d+)(?::\d+)*)?u$/;

const NAMED: Record<number, string> = { 9: "<tab>", 13: "<enter>", 27: "<escape>", 127: "<backspace>" };

// Turn raw terminal input into key notation, or null when it is not a single key.
export function parseKey(data: string): string | null {
	if (Object.prototype.hasOwnProperty.call(CSI_KEYS, data)) return CSI_KEYS[data] ?? null;
	if (data === "\x1b") return "<escape>";
	if (data === "\r") return "<enter>";
	if (data === "\t") return "<tab>";
	if (data === "\x7f") return "<backspace>";
	if (data === "\x08") return "C-h";
	if (data === "\n") return "C-j";
	if (data.length === 1) {
		const code = data.charCodeAt(0);
		if (code >= 1 && code <= 26) return "C-" + String.fromCharCode(code + 96);
		return code >= 32 && code !== 127 ? data : null;
	}
	if (data === "\x1b\x7f") return "M-<backspace>";
	if (data.length === 2 && data[0] === "\x1b" && data.charCodeAt(1) >= 32) return "M-" + data[1];
	const modified = /^\x1b\[27;(\d+);(\d+)~$/.exec(data);
	const csi = CSI_U.exec(modified ? "\x1b[" + modified[2] + ";" + modified[1] + "u" : data);
	if (!csi) return null;
	const code = Number(csi[1]);
	const mods = csi[2] ? Number(csi[2]) - 1 : 0;
	const ctrl = (mods & 4) !== 0;
	const alt = (mods & 2) !== 0;
	const shift = (mods & 1) !== 0;
	if (code === 127 && alt) return "M-<backspace>";
	// Emacs order: C- before M-, and S- only for a shifted letter with Ctrl.
	const prefix = (ctrl ? "C-" : "") + (alt ? "M-" : "");
	const named = NAMED[code];
	if (named !== undefined) return prefix + named;
	const char = String.fromCodePoint(code);
	if (ctrl) return prefix + (shift && /^[a-z]$/i.test(char) ? "S-" : "") + char.toLowerCase();
	return prefix + (shift ? char.toUpperCase() : char);
}

const SPECIAL = new RegExp("^(?:[CM]-)?<(?:" + SPECIAL_KEYS.join("|") + ")>$");
const CHAR_WITH_PREFIX = /^[CM]-[\x21-\x7e]$/;
const PRINTABLE = /^[\x21-\x7e]$/;
const SEQUENCE = /^[A-Za-z]{2,}$/;
const CTRL_SHIFT = /^C-S-[a-z]$/;
const CTRL_ALT = /^C-M-[\x21-\x7e]$/;
const CTRL_ALT_SHIFT = /^C-M-S-[a-z]$/;

// True for notation a user may write in modal-editor.json.
export function isValidKey(key: string): boolean {
	if (SPECIAL.test(key)) return true;
	if (CTRL_SHIFT.test(key) || CTRL_ALT.test(key) || CTRL_ALT_SHIFT.test(key)) return true;
	if (CHAR_WITH_PREFIX.test(key) || PRINTABLE.test(key)) return true;
	return SEQUENCE.test(key);
}

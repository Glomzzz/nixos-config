// Key notation shared with dotfiles/motion/keys.json:
//   h, W, $            a printable character
//   C-d, M-h           Ctrl or Alt with a character
//   C-M-h              Ctrl and Alt with a character
//   C-S-h              Ctrl and Shift with a letter
//   C-M-S-h            Ctrl, Alt and Shift with a letter
//   <left>, C-<left>   a special key, with optional Ctrl, Alt and Shift prefixes (C-M-S- order)
//   M-SPC              Alt with Space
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
// Modified cursor and editing keys: ESC [ 1 ; modifiers letter, and ESC [ number ; modifiers ~.
const CSI_LETTER = /^\x1b\[1;(\d+)(?::\d+)?([ABCDHF])$/;
const CSI_TILDE = /^\x1b\[(\d+);(\d+)(?::\d+)?~$/;
const LETTER_KEYS: Record<string, string> = { A: "up", B: "down", C: "right", D: "left", H: "home", F: "end" };
const TILDE_KEYS: Record<string, string> = { "1": "home", "7": "home", "4": "end", "8": "end", "3": "delete", "5": "prior", "6": "next" };

// The C-, M- and S- prefix for an xterm modifier parameter (1 + bits: Shift 1, Alt 2, Ctrl 4).
function prefixOf(param: number, shift = true): string {
	const mods = param - 1;
	return ((mods & 4) !== 0 ? "C-" : "") + ((mods & 2) !== 0 ? "M-" : "") + (shift && (mods & 1) !== 0 ? "S-" : "");
}

const NAMED: Record<number, string> = { 9: "<tab>", 13: "<enter>", 27: "<escape>", 127: "<backspace>" };

// Turn raw terminal input into key notation, or null when it is not a single key.
export function parseKey(data: string): string | null {
	if (Object.prototype.hasOwnProperty.call(CSI_KEYS, data)) return CSI_KEYS[data] ?? null;
	const letter = CSI_LETTER.exec(data);
	if (letter) return prefixOf(Number(letter[1])) + "<" + LETTER_KEYS[letter[2]!] + ">";
	const tilde = CSI_TILDE.exec(data);
	if (tilde && tilde[1] !== "27" && TILDE_KEYS[tilde[1]!] !== undefined) {
		return prefixOf(Number(tilde[2])) + "<" + TILDE_KEYS[tilde[1]!] + ">";
	}
	if (data === "\x1b[Z") return "S-<tab>";
	if (data === "\x1b ") return "M-SPC";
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
	if (named !== undefined) return prefix + (shift ? "S-" : "") + named;
	if (code === 32) return prefix + (shift ? "S-" : "") + "SPC";
	const char = String.fromCodePoint(code);
	if (ctrl) return prefix + (shift && /^[a-z]$/i.test(char) ? "S-" : "") + char.toLowerCase();
	return prefix + (shift ? char.toUpperCase() : char);
}

const SPECIAL = new RegExp("^(?:C-)?(?:M-)?(?:S-)?<(?:" + SPECIAL_KEYS.join("|") + ")>$");
const SPACE = /^(?:C-)?(?:M-)?(?:S-)?SPC$/;
const CHAR_WITH_PREFIX = /^[CM]-[\x21-\x7e]$/;
const PRINTABLE = /^[\x21-\x7e]$/;
const SEQUENCE = /^[A-Za-z]{2,}$/;
const CTRL_SHIFT = /^C-S-[a-z]$/;
const CTRL_ALT = /^C-M-[\x21-\x7e]$/;
const CTRL_ALT_SHIFT = /^C-M-S-[a-z]$/;

// True for notation a user may write in modal-editor.json.
export function isValidKey(key: string): boolean {
	if (SPECIAL.test(key) || (SPACE.test(key) && key !== "SPC")) return true;
	if (CTRL_SHIFT.test(key) || CTRL_ALT.test(key) || CTRL_ALT_SHIFT.test(key)) return true;
	if (CHAR_WITH_PREFIX.test(key) || PRINTABLE.test(key)) return true;
	return SEQUENCE.test(key);
}

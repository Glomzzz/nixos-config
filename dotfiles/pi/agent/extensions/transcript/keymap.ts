// The /transcript viewer's own keys.  They are the old motion state of dotfiles/motion/keys.json
// (before the prompt went non-modal), so the viewer's keys do not change.  The prompt and the
// other programs use the shared default keys instead.
export const VIEW_KEYS: Record<string, string[]> = {
	"char-left": [
		"h",
		"C-h"
	],
	"char-right": [
		"l",
		"C-l"
	],
	"line-down": [
		"j",
		"C-j"
	],
	"line-up": [
		"k",
		"C-k"
	],
	"word-forward": [
		"w",
		"M-l"
	],
	"word-backward": [
		"b",
		"M-h"
	],
	"word-end": [
		"e"
	],
	"WORD-forward": [
		"W"
	],
	"WORD-backward": [
		"B"
	],
	"WORD-end": [
		"E"
	],
	"ctrl-word-forward": [
		"C-<right>"
	],
	"ctrl-word-backward": [
		"C-<left>"
	],
	"line-start": [
		"0",
		"C-S-h"
	],
	"first-non-blank": [
		"^"
	],
	"line-end": [
		"$",
		"C-S-l"
	],
	"paragraph-forward": [
		"}",
		"M-j"
	],
	"paragraph-backward": [
		"{",
		"M-k"
	],
	"buffer-start": [
		"gg"
	],
	"buffer-end": [
		"G"
	],
	"half-page-down": [
		"C-d"
	],
	"half-page-up": [
		"C-u"
	],
	"page-down": [
		"C-f"
	],
	"page-up": [
		"C-b"
	],
	"line-scroll-down": [
		"C-e"
	],
	"line-scroll-up": [
		"C-y"
	],
	"screen-top": [
		"H"
	],
	"screen-middle": [
		"M"
	],
	"screen-bottom": [
		"L"
	],
	"match-bracket": [
		"%"
	],
	"clear": [
		"C-q"
	],
	"quit": [
		"C-q"
	]
};

// The viewer's keys: each key with the actions bound to it, in definition order.
export interface ViewKeymap {
	tables: Map<string, string[]>;
}

export function buildViewKeymap(): ViewKeymap {
	const tables = new Map<string, string[]>();
	for (const [action, keys] of Object.entries(VIEW_KEYS)) {
		for (const key of keys) tables.set(key, [...(tables.get(key) ?? []), action]);
	}
	return { tables };
}

// The action that wins when a key has more than one: the later one.
export function actionFor(keymap: ViewKeymap, key: string): string | undefined {
	const names = keymap.tables.get(key);
	return names?.[names.length - 1];
}

// True when a binding is longer than prefix and starts with it (gg for g).
export function hasPrefix(keymap: ViewKeymap, prefix: string): boolean {
	for (const key of keymap.tables.keys()) {
		if (key.length > prefix.length && key.startsWith(prefix)) return true;
	}
	return false;
}

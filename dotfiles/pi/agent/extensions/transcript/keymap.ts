// The viewer's keys: the shared default keys of its motion actions (dotfiles/motion/keys.json,
// read through modal-editor/defaults).  Arrow keys and the search keys are in view.ts.
import { DEFAULTS } from "../modal-editor/defaults";
import { MOTION_ACTIONS } from "./motions";

export const VIEW_KEYS: Record<string, string[]> = Object.fromEntries(
	[...MOTION_ACTIONS, "page-up", "page-down"].map((name) => [name, DEFAULTS.actions[name]?.default ?? []]),
);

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

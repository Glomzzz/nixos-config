import { isValidKey } from "./keys";

// The states a binding can name.  default is every key the editor handles.  completion is the
// candidate-list keys in keys.json; ModalEditor uses them while pi's autocomplete list is open or about to open.
export const STATES = ["default", "completion"] as const;
export type State = (typeof STATES)[number];
export type Bindings = Partial<Record<State, string[]>>;

export interface ActionFile {
	actions: Record<string, Bindings>;
}

export interface Keymap {
	actions: Map<string, Bindings>;
	tables: Record<State, Map<string, string[]>>;
	issues: string[];
}

function isObject(value: unknown): value is Record<string, unknown> {
	return typeof value === "object" && value !== null && !Array.isArray(value);
}

// Build the key tables from the defaults, then apply the user file on top.
// A state listed by the user replaces that action's keys in the state; an empty
// list unbinds them.  Problems are collected in issues instead of thrown, so a
// bad line never stops the editor from working.
export function buildKeymap(defaults: ActionFile, user?: unknown): Keymap {
	const issues: string[] = [];
	const actions = new Map<string, Bindings>();
	for (const [name, bindings] of Object.entries(defaults.actions)) actions.set(name, { ...bindings });

	if (user !== undefined) {
		if (!isObject(user) || !isObject(user.actions)) {
			issues.push('user keys: expected an object with an "actions" object');
		} else {
			for (const [name, spec] of Object.entries(user.actions)) {
				if (!isObject(spec)) {
					issues.push(name + ": expected an object of states");
					continue;
				}
				if (!actions.has(name)) issues.push(name + ": unknown action (no command)");
				const bindings: Bindings = { ...actions.get(name) };
				for (const [state, keys] of Object.entries(spec)) {
					if (!(STATES as readonly string[]).includes(state)) {
						issues.push(name + ": unknown state " + state);
						continue;
					}
					if (!Array.isArray(keys) || !keys.every((key) => typeof key === "string")) {
						issues.push(name + "." + state + ": expected a list of keys");
						continue;
					}
					bindings[state as State] = (keys as string[]).filter((key) => {
						if (isValidKey(key)) return true;
						issues.push(name + "." + state + ': invalid key "' + key + '"');
						return false;
					});
				}
				actions.set(name, bindings);
			}
		}
	}

	const tables = {} as Record<State, Map<string, string[]>>;
	for (const state of STATES) tables[state] = new Map<string, string[]>();
	for (const [name, bindings] of actions) {
		for (const state of STATES) {
			for (const key of bindings[state] ?? []) {
				const names = tables[state].get(key) ?? [];
				names.push(name);
				tables[state].set(key, names);
			}
		}
	}
	return { actions, tables, issues };
}

// Every action bound to key in state, in definition order.
export function actionsFor(keymap: Keymap, state: State, key: string): string[] {
	return keymap.tables[state].get(key) ?? [];
}

// The action that wins when a key has more than one: the later one.
export function actionFor(keymap: Keymap, state: State, key: string): string | undefined {
	const names = keymap.tables[state].get(key);
	return names?.[names.length - 1];
}

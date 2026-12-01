// pi-only actions: the operators, edits, and insert keys that are not in dotfiles/motion/keys.json.
import type { ActionFile } from "./keymap";

export const OWN_ACTIONS: ActionFile["actions"] = {
	"operator-delete": {
		"normal": [
			"d"
		]
	},
	"operator-change": {
		"normal": [
			"c"
		]
	},
	"operator-yank": {
		"normal": [
			"y"
		]
	},
	"delete-char": {
		"normal": [
			"x"
		]
	},
	"delete-char-before": {
		"normal": [
			"X"
		]
	},
	"delete-to-end": {
		"normal": [
			"D"
		]
	},
	"change-to-end": {
		"normal": [
			"C"
		]
	},
	"yank-line": {
		"normal": [
			"Y"
		]
	},
	"paste-after": {
		"normal": [
			"p"
		]
	},
	"paste-before": {
		"normal": [
			"P"
		]
	},
	"undo": {
		"normal": [
			"u"
		]
	},
	"insert-before": {
		"normal": [
			"i"
		]
	},
	"insert-after": {
		"normal": [
			"a"
		]
	},
	"insert-line-start": {
		"normal": [
			"I"
		]
	},
	"insert-line-end": {
		"normal": [
			"A"
		]
	},
	"open-below": {
		"normal": [
			"o"
		]
	},
	"open-above": {
		"normal": [
			"O"
		]
	},
	"insert-buffer-start": {
		"insert": [
			"M-<"
		]
	},
	"insert-buffer-end": {
		"insert": [
			"M->"
		]
	}
};

// Generated from dotfiles/motion/keys.json (shared motion actions) plus this editor's
// own actions: operators, edits, and pi-only insert keys.  test/defaults.test.ts checks the
// shared part against the file.
import type { ActionFile } from "./keymap";

export const DEFAULTS: ActionFile = {
	actions: {
	  "char-left": {
	    "normal": [
	      "h",
	      "C-h"
	    ],
	    "visual": [
	      "h",
	      "C-h"
	    ],
	    "motion": [
	      "h",
	      "C-h"
	    ],
	    "insert": [
	      "C-h"
	    ]
	  },
	  "char-right": {
	    "normal": [
	      "l",
	      "C-l"
	    ],
	    "visual": [
	      "l",
	      "C-l"
	    ],
	    "motion": [
	      "l",
	      "C-l"
	    ],
	    "insert": [
	      "C-l"
	    ]
	  },
	  "line-down": {
	    "normal": [
	      "j",
	      "C-j"
	    ],
	    "visual": [
	      "j",
	      "C-j"
	    ],
	    "motion": [
	      "j",
	      "C-j"
	    ],
	    "insert": [
	      "C-j"
	    ]
	  },
	  "line-up": {
	    "normal": [
	      "k",
	      "C-k"
	    ],
	    "visual": [
	      "k",
	      "C-k"
	    ],
	    "motion": [
	      "k",
	      "C-k"
	    ],
	    "insert": [
	      "C-k"
	    ]
	  },
	  "word-forward": {
	    "normal": [
	      "w",
	      "M-l"
	    ],
	    "visual": [
	      "w",
	      "M-l"
	    ],
	    "motion": [
	      "w",
	      "M-l"
	    ]
	  },
	  "word-backward": {
	    "normal": [
	      "b",
	      "M-h"
	    ],
	    "visual": [
	      "b",
	      "M-h"
	    ],
	    "motion": [
	      "b",
	      "M-h"
	    ]
	  },
	  "word-end": {
	    "normal": [
	      "e"
	    ],
	    "visual": [
	      "e"
	    ],
	    "motion": [
	      "e"
	    ]
	  },
	  "WORD-forward": {
	    "normal": [
	      "W"
	    ],
	    "visual": [
	      "W"
	    ],
	    "motion": [
	      "W"
	    ]
	  },
	  "WORD-backward": {
	    "normal": [
	      "B"
	    ],
	    "visual": [
	      "B"
	    ],
	    "motion": [
	      "B"
	    ]
	  },
	  "WORD-end": {
	    "normal": [
	      "E"
	    ],
	    "visual": [
	      "E"
	    ],
	    "motion": [
	      "E"
	    ]
	  },
	  "insert-word-forward": {
	    "insert": [
	      "M-l"
	    ]
	  },
	  "insert-word-backward": {
	    "insert": [
	      "M-h"
	    ]
	  },
	  "word-delete-backward": {
	    "insert": [
	      "M-<backspace>"
	    ]
	  },
	  "ctrl-word-forward": {
	    "normal": [
	      "C-<right>"
	    ],
	    "visual": [
	      "C-<right>"
	    ],
	    "motion": [
	      "C-<right>"
	    ],
	    "insert": [
	      "C-<right>"
	    ]
	  },
	  "ctrl-word-backward": {
	    "normal": [
	      "C-<left>"
	    ],
	    "visual": [
	      "C-<left>"
	    ],
	    "motion": [
	      "C-<left>"
	    ],
	    "insert": [
	      "C-<left>"
	    ]
	  },
	  "line-start": {
	    "normal": [
	      "0"
	    ],
	    "visual": [
	      "0"
	    ],
	    "motion": [
	      "0"
	    ]
	  },
	  "first-non-blank": {
	    "normal": [
	      "^"
	    ],
	    "visual": [
	      "^"
	    ],
	    "motion": [
	      "^"
	    ]
	  },
	  "line-end": {
	    "normal": [
	      "$"
	    ],
	    "visual": [
	      "$"
	    ],
	    "motion": [
	      "$"
	    ]
	  },
	  "paragraph-forward": {
	    "normal": [
	      "}",
	      "M-j"
	    ],
	    "visual": [
	      "}",
	      "M-j"
	    ],
	    "motion": [
	      "}",
	      "M-j"
	    ],
	    "insert": [
	      "M-j"
	    ]
	  },
	  "paragraph-backward": {
	    "normal": [
	      "{",
	      "M-k"
	    ],
	    "visual": [
	      "{",
	      "M-k"
	    ],
	    "motion": [
	      "{",
	      "M-k"
	    ],
	    "insert": [
	      "M-k"
	    ]
	  },
	  "buffer-start": {
	    "normal": [
	      "gg"
	    ],
	    "visual": [
	      "gg"
	    ],
	    "motion": [
	      "gg"
	    ]
	  },
	  "buffer-end": {
	    "normal": [
	      "G"
	    ],
	    "visual": [
	      "G"
	    ],
	    "motion": [
	      "G"
	    ]
	  },
	  "half-page-down": {
	    "normal": [
	      "C-d"
	    ],
	    "visual": [
	      "C-d"
	    ],
	    "motion": [
	      "C-d"
	    ]
	  },
	  "half-page-up": {
	    "normal": [
	      "C-u"
	    ],
	    "visual": [
	      "C-u"
	    ],
	    "motion": [
	      "C-u"
	    ]
	  },
	  "page-down": {
	    "normal": [
	      "C-f"
	    ],
	    "visual": [
	      "C-f"
	    ],
	    "motion": [
	      "C-f"
	    ]
	  },
	  "page-up": {
	    "normal": [
	      "C-b"
	    ],
	    "visual": [
	      "C-b"
	    ],
	    "motion": [
	      "C-b"
	    ]
	  },
	  "line-scroll-down": {
	    "normal": [
	      "C-e"
	    ],
	    "visual": [
	      "C-e"
	    ],
	    "motion": [
	      "C-e"
	    ]
	  },
	  "line-scroll-up": {
	    "normal": [
	      "C-y"
	    ],
	    "visual": [
	      "C-y"
	    ],
	    "motion": [
	      "C-y"
	    ]
	  },
	  "jump-back": {
	    "normal": [
	      "C-o"
	    ]
	  },
	  "jump-forward": {
	    "normal": [
	      "C-i"
	    ]
	  },
	  "screen-top": {
	    "normal": [
	      "H"
	    ],
	    "visual": [
	      "H"
	    ],
	    "motion": [
	      "H"
	    ]
	  },
	  "screen-middle": {
	    "normal": [
	      "M"
	    ],
	    "visual": [
	      "M"
	    ],
	    "motion": [
	      "M"
	    ]
	  },
	  "screen-bottom": {
	    "normal": [
	      "L"
	    ],
	    "visual": [
	      "L"
	    ],
	    "motion": [
	      "L"
	    ]
	  },
	  "match-bracket": {
	    "normal": [
	      "%"
	    ],
	    "visual": [
	      "%"
	    ],
	    "motion": [
	      "%"
	    ]
	  },
	  "completion-next": {
	    "completion": [
	      "C-n"
	    ]
	  },
	  "completion-previous": {
	    "completion": [
	      "C-p"
	    ]
	  },
	  "completion-half-page-down": {
	    "completion": [
	      "C-d"
	    ]
	  },
	  "completion-half-page-up": {
	    "completion": [
	      "C-u"
	    ]
	  },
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
	},
};

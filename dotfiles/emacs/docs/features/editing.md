# Editing

Project editing policies, pairing, delimiter colors, and resource limits.

## Project Editing Policies

Save-time whitespace cleanup defaults to code/config buffers only; text,
Markdown, and Org keep meaningful trailing spaces.  Set
`editor/trim-trailing-whitespace` to nil in `.dir-locals.el` to disable it
for a project, or t to opt a text buffer in.  Remote/large buffers still skip
cleanup.  Formatters continue to own their language's formatting rules.
Sentence/fill patterns and bidirectional text layout use Emacs/major-mode
defaults rather than global handwritten regexes or forced left-to-right text.

## Shared Resource Limits

`modules/core/buffers.el` owns `buffers/feature-size-limit` (2 MiB-sized
character count by default), used by pairing, whitespace cleanup, highlighting,
line numbers, automatic completion, and Git markers.
`buffers/color-preview-size-limit` defaults to 1 MiB-sized character count.
Customize either limit; nil removes the size restriction.
Other package-specific limits remain in their own package options.

## Delimiter Nesting Colors

`modules/ui/ui.el` declares Rainbow Delimiters through the normal package
bootstrap.  It loads on first eligible programming/config buffer, with
explicit hooks for `yaml-mode` and `yaml-ts-mode` as well.  Five depth colors
cycle for deeper nesting; theme/package faces choose the actual colors.
No Tree-sitter parser is required, so Emacs Lisp buffers benefit too.
YAML colors apply to inline brackets/braces, not indentation levels.

Automatic activation skips remote, large, special, and minibuffer buffers,
using `buffers/feature-size-limit`.  So Long disables the mode for very long
lines and restores it on revert.  Show Paren continues to highlight the
matching delimiter, while Fingertip retains ownership of structural editing;
neither one's settings or shortcuts are changed.  Toggle the colors with
`SPC SPC rainbow-delimiters-mode` and customize
`rainbow-delimiters-max-face-count` to change the color cycle length.

## Pairing and Structural Editing

`modules/feat/editing/pairs.el` uses
[Fingertip](https://github.com/manateelazycat/fingertip), installed from Git
through `packages/declare-vc`.  Smartparens and its language rules have been
removed; `electric-pair-mode` stays disabled so only one engine owns pairing.
Run the package bootstrap, then restart Emacs to apply this replacement.
Already installed Smartparens files are left untouched but are no longer used.

Fingertip's VC build runs `scripts/patch-fingertip.el` before byte/native
compilation to add missing declarations for its optional SGML, web-mode, and
IELM functions.  Only Fingertip is added to `package-vc-allow-build-commands`;
other VC packages are not authorized by this change.  The patch is idempotent,
preserves upstream declarations, and does not load or install optional modes
or suppress compiler warnings.  Reinstalls and `SPC SPC package-vc-upgrade` use the
same build step.  Normal startup does not rewrite package sources.  An existing
checkout can be patched once by running the script from its directory with
`emacs --batch -Q -l /path/to/emacs/scripts/patch-fingertip.el -f pairs/patch-fingertip`,
then recompiling `fingertip.el`.

Automatic activation requires **an active Tree-sitter parser** and a mode in
`pairs/enabled-modes` (programming/config modes, Markdown/Org, and
`typst-ts-mode` by default).  This covers the configured Tree-sitter language
modes, including TSX and Typst.  Emacs Lisp, Org, Markdown, Haskell, and other
parser-free/fallback buffers keep ordinary insertion, **without automatic
pairing**.  No compatibility layer or second pairing engine is installed.
Minibuffers, terminals, special/read-only buffers, and buffers of 2 MiB or more
skip activation.  So Long also disables Fingertip for very long lines.
If you manually create a parser after entering a mode, run `M-: (pairs/enable)`
to recheck eligibility; no grammar is installed just to enable pairing.

Fingertip owns `()` / `[]` / `{}`, their Chinese equivalents `（）` / `「」` /
`【】`, and quotes.  `<`, `>`, `%`, and `=` stay literal.  Upstream leaves Rust
apostrophes literal, so lifetimes and labels do not acquire extra quotes.
Space inside empty braces/brackets adds padding; RET splits empty pairs and
indents.  **Backspace** (`DEL` and graphical `<backspace>`) uses ordinary
Emacs deletion: it deletes the character to the left, including opening/closing
brackets and quotes, instead of protecting them or moving across them.  Between
an empty pair, it deletes only the opening delimiter and leaves the closing one.
`C-d` still protects nonempty delimiters; `C-k` uses Fingertip's structural kill.
Closing brackets can jump out across the remaining contents of a pair.  Apart
from Backspace, these are upstream Fingertip semantics, not the previous
non-strict Smartparens policies.

A double quote typed **inside a string inserts an escaped quote** instead of
skipping the closing quote; move right to leave the string.  Use the explicit
wrapping commands below to choose delimiters around a selection.  Ordinary
selection replacement and programmatic snippet insertion remain unchanged.
`C-q` inserts a literal character.  Backspace can leave delimiters unbalanced;
disable the mode temporarily for ordinary forward deletion or other
unstructured editing.

Fingertip's structural commands have no prefix. Run them by name with `SPC SPC` (the `fingertip-` commands). `SPC SPC fingertip-mode` toggles the mode, and `SPC SPC describe-minor-mode` lists its active bindings. Upstream's suggested Meta bindings are not used: they conflict with snippets, registers, and Eldoc scrolling.

After disabling it, use `SPC SPC fingertip-mode` to enable it again only in a
buffer with an active parser.  The old Smartparens slurp/barf, raise, and angle
wrapping shortcuts are not retained: Fingertip has no direct equivalents.
`pairs/enabled-modes` controls eligibility, not the parser requirement.

Structural navigation (next or previous syntax node, beginning of the enclosing definition, matching paren) is also `SPC SPC` only. The `C-x C-h f` menu is retired.

## Undo History

`undo-tree` (`modules/feat/editing/undo.el`) keeps every edit branch, not a
single linear list.  `global-undo-tree-mode` enables it in ordinary buffers.

| Key | Action |
| --- | --- |
| `C-z` | Undo (`undo-tree-undo`) |
| `C-S-z` | Redo (`undo-tree-redo`) |
| `SPC u u` | Visualize the undo tree (`undo-tree-visualize`) |
| `SPC u s` / `SPC u l` | Save / load the history |

`C-/` and `C-_` are unbound, so `C-z` is the only text undo key.  `C-x` is
cut, so `C-x u` no longer undoes or visualizes; use `SPC u u`.  The tree is
kept in memory (`undo-tree-auto-save-history` is nil), so it is discarded when
the buffer is killed or Emacs exits.

Saved history goes to `(cache/folder "undo-tree")`, not beside the edited file, so
no `.~undo-tree~` files appear in project directories.

## Multiple Cursors

Multiple cursors use evil-mc (`modules/feat/editing/multi-cursor.el`). The old
`C->`, `C-<`, `C-c C-<`, and `C-x C-h m` keys are retired.

evil-mc's installed sources need `scripts/patch-evil-mc.el` so compilation is clean.
It adds declarations for symbols defined in other files, renames unused or
shadowing arguments, replaces obsolete `point-at-bol` and `point-at-eol` with
`pos-bol` and `pos-eol`, and adds `:group` to `global-evil-mc-mode`.  The three
`defadvice` forms stay, under `with-no-warnings`, because teardown removes them
with `ad-remove-advice`.  Run it from that checkout, then recompile:

```sh
cd ~/.cache/emacs/elpa/evil-mc-20241025.2045
emacs --batch -Q -l /path/to/emacs/scripts/patch-evil-mc.el -f multi-cursor/patch-evil-mc
```

Reinstalls and upgrades replace the files, so rerun the script afterwards.
Unlike Fingertip, evil-mc has no build step to hook it into.

| Key | Action |
| --- | --- |
| `C-n` / `C-p` | Next / previous match while cursors exist; otherwise line motion |
| `C-S-n` / `C-S-p` | Skip a match and go to the next / previous one |
| `Esc` | Clear multiple cursors in Normal state |
| `SPC M a` | Cursor on every match |
| `SPC M h` | Cursor at point |
| `SPC M i` / `SPC M e` | Cursor at the start / end of the visual selection |
| `SPC M s` / `SPC M r` | Pause / resume cursors |

## Chinese Word Motion

`modules/feat/editing/chinese-words.el` loads `cns.el` from
[kanglmf/emacs-chinese-word-segmentation](https://github.com/kanglmf/emacs-chinese-word-segmentation)
through `packages/declare-vc`, so `SPC SPC packages/bootstrap` installs it like the
other VC packages.  Its segmenter, `cnws`, comes from NixOS
(`pkgs/by-name/chinese-word-segmentation/package.nix`, installed by `modules/home/programs/emacs/packages.nix`).
The Jieba dictionaries live beside it under `share/chinese-word-segmentation/dict/`,
and the module finds them from the `cnws` location; nothing is configured by hand.

When a small file opens and contains Han characters, `cns-mode` turns on.  Its
commands replace the word keys in that buffer: `M-f` / `M-b` (Emacs state) move by Chinese
words, `M-d` / `M-DEL` / `C-<delete>` / `C-<backspace>` kill them, and `M-t`
transposes them.  Buffers without Han text keep the usual Emacs word commands.  Normal and Visual
states have no Meta keys, so Chinese word motion is unavailable there; in Insert
state `M-h` and `M-l` use the standard word commands.
Han text inserted later, by typing, pasting, or an input method, enables it too in
small buffers.  The check runs after each change, and the mode turns on from a
timer once the command finishes, so the segmenter never starts inside a change hook.  Without `cnws` on
`exec-path`, or without the `cns` package, Chinese files open normally.

The segmenter runs as one process per Emacs session (`cns-process-type` is
`shell`).  The protocol is line-based: Emacs writes one sentence and a newline
to `cnws`'s stdin, and reads one reply line of the form
`["中文", "分词"]: 2 2` from stdout.  Only the word lengths after `: ` are used.
Opening the first Chinese file waits briefly while the dictionaries load.

## Editing keys

Editing is non-modal: there are no Evil states. Copy, cut, paste, undo, and redo use `C-c`, `C-x`, `C-v`, `C-z`, and `C-S-z` in every buffer. The `C-SPC` leader and mode-local `C-SPC ,` keys are listed in [Leader keys](leader.md), and cursor motion in `docs/motion-keys.md` in the nixos-config repository.

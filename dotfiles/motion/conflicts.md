# Motion key conflicts

One row per binding that collides with the navigation layer in `keys.json` (C-h, C-j, C-k, C-l, M-h, M-l, M-j, M-k, C-M-h, C-M-l, C-M-k, C-M-j). Status values: `done`, `pending` (with the plan step), `no change` (checked, no collision), `accepted` (collision kept by decision).

Upstream defaults were checked for fuzzel, mpv (celluloid), swaync, waybar and plannotator. The layer sends Left, Right, Up, Down, Home, End, Ctrl+Left, Ctrl+Right, Ctrl+Up and Ctrl+Down, so a binding on the original chord stops firing.

| Program | Binding | Conflict | Action | Status |
| --- | --- | --- | --- | --- |
| niri | Mod+Ctrl+H, Mod+Ctrl+J, Mod+Ctrl+K, Mod+Ctrl+L | duplicate of Mod+Ctrl+Left, Down, Up, Right | delete | done (step 3) |
| niri | Mod+Shift+Ctrl+H, J, K, L | duplicate of Mod+Shift+Ctrl+Left, Down, Up, Right | delete | done (step 3) |
| niri | Mod+Alt+H, J, K, L | duplicate of Mod+Alt+Left, Page_Down, Page_Up, Right | delete | done (step 3) |
| niri | Mod+Shift+Alt+H, Mod+Shift+Alt+L (swap-window-left, -right) | no arrow twin | move to Mod+Shift+Alt+Left and Mod+Shift+Alt+Right | done (step 3) |
| niri | Super+Ctrl+H/J/K/L, Super+Alt+H/J/K/L and Super+Shift+Ctrl+H/J/K/L after keyd | keyd would turn them into Super+arrow | pass through unchanged (keyd composite layers, all seven Super combinations) | done (step 7); verify in step 11 |
| Emacs `feat/editing/pairs.el` | C-k fingertip-kill (pairs.el:93) | motion map shadows C-k | move to C-SPC k k (leader.el) | done (step 4) |
| Emacs minibuffer `feat/completion/minibuffer.el` | C-k vertico-previous | motion is off in the minibuffer | none | no change |
| Emacs vterm, term, comint, eat | C-h, C-j, C-k, C-l, M-h, M-j, M-k, M-l reach the shell as arrows | motion layer is off in these buffers; keyd translates the keys | keep | accepted (decision 2) |
| nushell `dotfiles/nushell/config.nu` 5-10 | comment said Ctrl+H and Ctrl+J arrive distinct from Backspace and Enter | keyd sends arrows for them; motion-keys.nu is generated from keys.json and still needed without keyd | comment updated; no binding removed | done (step 5) |
| scrollback viewer `dotfiles/nushell/scrollback.nu` | Ctrl+H/L, Alt+H/L, Ctrl+Alt+H/L/K/J | keyd sends Left, Right, Home, End, Ctrl+Home and Ctrl+End; the viewer reads keys.json | verify each chord in the matrix | pending (step 11) |
| pi transcript `dotfiles/pi/agent/extensions/transcript` | same chords as the viewer | same as the viewer | verify in the matrix | pending (step 11) |
| pi prompt `dotfiles/pi/agent/keybindings.json` | ctrl+p, ctrl+n, alt+p, alt+n, alt+v, ctrl+alt+x, n, f, v | none of the layer keys | none | no change |
| kitty `dotfiles/kitty/kitty.conf` | ctrl+c, ctrl+v, ctrl+alt+y, kitty_mod+* | none of the layer keys | none | no change |
| tmux `dotfiles/tmux/tmux.conf` | copy-mode-vi C-n, C-p | none of the layer keys | none | no change |
| fuzzel (upstream default) | C-h delete-prev; C-k delete-line-forward | keyd sends Left and Up | delete-prev is BackSpace, delete-line-forward is Delete | accepted (decision 2) |
| fuzzel (upstream default) | M-h, M-l | unbound upstream; keyd sends Ctrl+Left and Ctrl+Right = cursor-left-word and cursor-right-word | none | no change (gain) |
| fuzzel (upstream default) | C-M-h, C-M-l | keyd sends Home and End = cursor-home and cursor-end | none | no change (gain) |
| swaync notification list (upstream default) | Up, Down, Return, Delete, BackSpace, C, D | none use Ctrl | none; C-j and C-k now move the list | no change |
| swaync control center (keyboard_shortcuts default true) | Escape, Caps_Lock close | Caps_Lock keysym is already Control_L under ctrl:nocaps | none | no change |
| waybar (upstream) | no key bindings; keyboard-state reads lock state only | none | none | no change |
| mpv in celluloid (upstream default) | ctrl+h toggles hwdec | keyd sends Left, which seeks back 5 seconds | the hwdec toggle is unreachable by Ctrl+H | accepted (decision 2) |
| mpv in celluloid (upstream default) | Home (seek to start) | keyd sends Home from C-M-h | none | no change (gain) |
| mpv in celluloid (upstream default) | Ctrl+Left and Ctrl+Right (sub-seek -1 and +1) | keyd sends them from M-h and M-l | previous and next subtitle | accepted (decision 2) |
| mpv in celluloid (upstream default) | ctrl+p select/menu | C-p is not translated | none | no change |
| plannotator (upstream docs) | Mod+B, Mod+Enter, Mod+S, Mod+F, Mod+., Mod+Z, Mod+P | none of the layer keys | none | no change |
| plannotator (upstream docs) | plain h, j, k, l in Vim mode (off by default) | keyd does not translate plain letters | none | no change |
| keyd on every keyboard | Right Shift tap (pinyin toggle in fcitx5) | layer(shift) swallowed a lone tap, so the toggle never saw Shift_R | `rightshift = overload(shift, rightshift)`: held is Shift, a lone tap sends Shift_R | done (right Shift tap fix) |
| keyd on every keyboard | Left Shift tap | same swallowed tap as right Shift had | not changed; you chose Right Shift only | done (decision: Right Shift only) |
| Firefox, Chromium, Electron, GTK | Ctrl+L, Ctrl+K, Ctrl+H, Ctrl+J; Alt+H/J/K/L menu mnemonics | keyd sends Left, Up, Right, Down | address bar on F6 or Alt+D | accepted (decision 2) |

## Per-app matrix (step 11)

- Run: keyd in the foreground, from the store build of `dotfiles/motion/keyd.conf`, with the 12 chords plain and with Shift, in Firefox, Kitty with nushell, Emacs, the pi prompt and a GTK text view; plus the address-bar keys, C-g and C-q, Caps Lock, Right Shift tap, and the Super binds.
- Result (user report, 2026-12-07 13:25): "works" for the matrix run. No failing case was named, and no per-chord or per-app results were given, so none are recorded beyond this line.

## Gaps found after the matrix

Found by checking what keyd sends for each chord against what each program binds. The matrix line above did not cover these.

| Program | Binding | Conflict | Action | Status |
| --- | --- | --- | --- | --- |
| Emacs `dotfiles/emacs/modules/feat/editing/keys.el` 125-128 | windmove on C-S-Left, C-S-Right, C-S-Up, C-S-Down | keyd sends these for Alt+Shift+h, l, k, j (word and paragraph select), so windmove runs instead of the selection. Visible with two or more windows only | windmove moved to the C-SPC w window hydra (arrow heads added) and the global C-S-arrow bindings removed | done |
| nushell prompt `dotfiles/motion/gen-motion-binds.nu` and pi prompt `dotfiles/pi/agent/extensions/modal-editor` | paragraph on Alt+K/J, text start and end on Ctrl+Alt+K/J, and their Shift forms | keyd sends C-Up, C-Down, C-Home, C-End and their Shift forms. None is bound: nushell has no Ctrl+Up, Ctrl+Down, Ctrl+Home or Ctrl+End binding, and pi maps no C-<up> or C-<home> key | not added (decision). Kitty is exempt from keyd (motion-focus.nu), so these programs keep their own keys | accepted (decision) |
| scrollback viewer `dotfiles/nushell/scrollback.nu` (notation and key-target) | same chords as the nushell prompt | the notation for C-up and C-home has no entry, so key-target runs plain up or home: paragraph moves one line, and text start moves to line start | not changed (decision). Inside kitty the keys are native, so the gap does not reach the viewer | accepted (decision) |

## Exemptions (motion-focus.nu)

| Program | Binding | Conflict | Action | Status |
| --- | --- | --- | --- | --- |
| kitty (nushell prompt, pi, scrollback viewer) and emacs | every navigation chord | keyd sends translated keys to apps that bind the chords themselves | `motion-focus` applies `keyd bind reset` with the pass-through lines while kitty or emacs has focus | done (code written; to test with keyd running) |

The per-app matrix above ran before the exemption existed. Repeat it with the exemption active.

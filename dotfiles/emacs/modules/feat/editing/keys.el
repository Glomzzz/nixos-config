;;; keys.el --- Global keybindings  -*- lexical-binding: t; -*-

;; gud binds C-x C-a while loading, which fails once C-x is the cut command.
;; Load it while C-x is still a prefix; its C-x keys are retired with the prefix.
(require 'gud)

;; Copy, cut, paste, undo, and redo use the same keys everywhere (see
;; evil.el for the Evil states).  Former C-x and C-c prefixes are gone; their
;; commands live under SPC (see leader.el).
(global-set-key (kbd "C-c") #'kill-ring-save)
(global-set-key (kbd "C-x") #'kill-region)
(global-set-key (kbd "C-v") #'yank)
(global-set-key (kbd "C-z") #'undo-tree-undo)
(global-set-key (kbd "C-S-z") #'undo-tree-redo)
(keymap-global-unset "C-/")
(keymap-global-unset "C-_")

(global-set-key (kbd "C-,") #'funcs/duplicate-line)
(global-set-key (kbd "C-M-z") 'rectangle-mark-mode)

;; M-x is removed everywhere (plan decision 2).  SPC SPC runs it; see leader.el.
(keymap-global-unset "M-x")

;; M-h moves to the previous word, as M-f and M-b do.  Its built-in binding,
;; mark-paragraph, is removed everywhere.
(keymap-global-set "M-h" #'backward-word)

(global-set-key (kbd "C-S-<left>")  'windmove-left)
(global-set-key (kbd "C-S-<down>")  'windmove-down)
(global-set-key (kbd "C-S-<up>")    'windmove-up)
(global-set-key (kbd "C-S-<right>") 'windmove-right)

(with-eval-after-load 'compile
  (define-key compilation-mode-map (kbd "r") #'compile)
  (with-eval-after-load 'leader
    (leader/move-c-prefix compilation-mode-map)))

;;; keys.el ends here

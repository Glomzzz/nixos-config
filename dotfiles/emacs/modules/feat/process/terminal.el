;;; terminal.el --- Vterm terminal integration -*- lexical-binding: t; -*-

(require 'packages)

(packages/declare 'vterm)
(use-package vterm
  :ensure nil
  :commands (vterm vterm-other-window)
  :custom
  (vterm-shell (or (getenv "SHELL")
                   (executable-find "fish")
                   "/bin/sh"))
  (vterm-max-scrollback 10000)
  )

;;; terminal.el ends here

;; The global Emacs-state copy and cut keys would take the keys a shell needs.
;; Inside vterm, C-c copies an active region and otherwise sends Ctrl+C to the
;; shell, so interrupt still works; C-x and C-z go to the shell; C-v pastes.
(defun vterm/copy-or-interrupt ()
  "Copy the active region, or send Ctrl+C to the shell when there is none."
  (interactive)
  (if (use-region-p)
      (kill-ring-save (region-beginning) (region-end))
    (vterm-send-C-c)))

(defun vterm/send-ctrl-z ()
  "Send Ctrl+Z to the shell (suspend the foreground job, as in any terminal)."
  (interactive)
  (vterm-send-key "z" nil nil t))

(defun vterm/evil-keys (&rest _)
  "Start vterm in Emacs state and bind the shell keys in insert and Emacs states.
Insert state is where the shell is typed into, so the keys must work there too."
  (evil-set-initial-state 'vterm-mode 'emacs)
  (evil-define-key* '(insert emacs) vterm-mode-map
    (kbd "C-c") #'vterm/copy-or-interrupt
    (kbd "C-x") #'vterm-send-C-x
    (kbd "C-v") #'vterm-yank
    (kbd "C-z") #'vterm/send-ctrl-z))

;; evil-collection's vterm setup resets the initial state to insert state, so
;; re-apply these keys after it runs.  The direct call covers a setup that ran first.
(advice-add 'evil-collection-vterm-setup :after #'vterm/evil-keys)
(with-eval-after-load 'vterm
  (vterm/evil-keys))

;; Emacs state carries the Vim motion keys (evil.el).  vterm's own map keeps the
;; shell keys: its map outranks the Emacs-state keys.  C-h is not in vterm's map
;; (vterm-keymap-exceptions), so keep it as help, as it was.
(with-eval-after-load 'vterm
  (evil-make-overriding-map vterm-mode-map 'emacs)
  (define-key vterm-mode-map (kbd "C-h") #'help-command))

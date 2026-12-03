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
  (vterm-max-scrollback 10000))

;; Inside vterm the shell keys belong to the shell (plan Q1).  C-h, C-j, C-k,
;; C-l and M-h, M-j, M-k, M-l go to the shell.  C-c copies an active region and
;; otherwise sends Ctrl+C, so interrupt still works.  C-x and C-z go to the shell;
;; C-v pastes.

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

(defun vterm/send-key-to-shell (letter modifier)
  "Return a command that sends LETTER with MODIFIER (ctrl or meta) to the shell."
  (lambda ()
    (interactive)
    (if (eq modifier 'ctrl)
        (vterm-send-key letter nil nil t)
      (vterm-send-key letter nil t nil))))

(with-eval-after-load 'vterm
  (define-key vterm-mode-map (kbd "C-c") #'vterm/copy-or-interrupt)
  (define-key vterm-mode-map (kbd "C-x") #'vterm-send-C-x)
  (define-key vterm-mode-map (kbd "C-v") #'vterm-yank)
  (define-key vterm-mode-map (kbd "C-z") #'vterm/send-ctrl-z)
  (dolist (letter '("h" "j" "k" "l"))
    (define-key vterm-mode-map (kbd (concat "C-" letter))
                (vterm/send-key-to-shell letter 'ctrl))
    (define-key vterm-mode-map (kbd (concat "M-" letter))
                (vterm/send-key-to-shell letter 'meta))))

;;; terminal.el ends here

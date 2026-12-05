;;; keys.el --- Global keys: shared motion, copy, cut, paste, undo, newline -*- lexical-binding: t; -*-

;; gud binds C-x C-a while loading, which fails once C-x is the cut command.
;; Load it while C-x is still a prefix; its C-x keys are retired with the prefix.
(require 'gud)
(require 'json)

;; The shared motion keys come from dotfiles/motion/keys.json, state default.
;; nushell and the pi prompt editor read the same file (plans/non-modal-emacs-keys.md).
(defconst keys/motion-file
  (expand-file-name "../../../../motion/keys.json"
                    (file-name-directory
                     (file-truename (or load-file-name buffer-file-name
                                        default-directory))))
  "The shared key file, dotfiles/motion/keys.json.")

;; The motion layer outranks Corfu's popup map, so C-j and C-k check whether a
;; candidate list is live and move through it when one is (plan Q2).
(defun keys/line-down ()
  "Move down one line, or to the next Corfu candidate while its list is live."
  (interactive)
  (if (and (bound-and-true-p completion-in-region-mode)
           (bound-and-true-p corfu--candidates))
      (call-interactively #'corfu-next)
    (call-interactively #'next-line)))

(defun keys/line-up ()
  "Move up one line, or to the previous Corfu candidate while its list is live."
  (interactive)
  (if (and (bound-and-true-p completion-in-region-mode)
           (bound-and-true-p corfu--candidates))
      (call-interactively #'corfu-previous)
    (call-interactively #'previous-line)))

(defconst keys/motion-commands
  '((char-left . backward-char)
    (char-right . forward-char)
    (line-down . keys/line-down)
    (line-up . keys/line-up)
    (word-backward . backward-word)
    (word-forward . forward-word)
    (paragraph-backward . backward-paragraph)
    (paragraph-forward . forward-paragraph)
    (line-start . move-beginning-of-line)
    (line-end . move-end-of-line)
    (buffer-start . beginning-of-buffer)
    (buffer-end . end-of-buffer)
    (quit . kill-current-buffer))
  "The Emacs command for each shared action that binds globally.")

(defun keys/read-motion-file ()
  "Return the actions in `keys/motion-file'.
Each entry is (ACTION . ((STATE . KEYS) ...)), with symbols for names and lists of
key strings for KEYS."
  (with-temp-buffer
    (insert-file-contents keys/motion-file)
    (cdr (assq 'actions (json-parse-buffer :object-type 'alist :array-type 'list)))))

;; Motion keys win over every mode's own key on the same chord (plan D11, #285).
;; A mode map is searched before the global map, so the motion keys live in an
;; emulation keymap, which is searched before any mode map.  It is off in terminal
;; buffers, which keep their keys for the shell (Q1), and in the minibuffer, where
;; its completion maps keep their keys; the global bindings still apply there.
(defvar keys/motion-map (make-sparse-keymap)
  "The shared motion keys, searched before any mode's keymap.")

(defvar-local keys/motion-active t
  "Non-nil when `keys/motion-map' applies in this buffer.")

(add-to-list 'emulation-mode-map-alists
             `((keys/motion-active . ,keys/motion-map)))

(defun keys/shifted-key (key)
  "Return KEY with Shift added, or nil when it has no shifted form.
C-h becomes C-S-h and M-h becomes M-H; M-< has none."
  (cond ((string-match "\\`C-\\([a-z]\\)\\'" key)
         (format "C-S-%s" (match-string 1 key)))
        ((string-match "\\`M-\\([a-z]\\)\\'" key)
         (format "M-%s" (upcase (match-string 1 key))))))

(defun keys/shift-select (command)
  "Return a command that starts a selection when none is active, then runs COMMAND."
  (lambda ()
    (interactive)
    (unless (use-region-p) (push-mark nil t t))
    (call-interactively command)))

(defun keys/apply-motion-keys ()
  "Bind each shared action's default keys to its Emacs command, and Shift to select."
  (dolist (action (keys/read-motion-file))
    (let ((command (cdr (assq (car action) keys/motion-commands)))
          (keys (cdr (assq 'default (cdr action)))))
      (when command
        (dolist (key keys)
          (global-set-key (kbd key) command)
          (define-key keys/motion-map (kbd key) command)
          (when-let ((shifted (keys/shifted-key key)))
            (let ((select (keys/shift-select command)))
              (global-set-key (kbd shifted) select)
              (define-key keys/motion-map (kbd shifted) select))))))))

(keys/apply-motion-keys)

(dolist (hook '(term-mode-hook comint-mode-hook vterm-mode-hook eat-mode-hook
                minibuffer-setup-hook))
  (add-hook hook (lambda () (setq-local keys/motion-active nil))))

;; Keys the shared file does not name (plan decisions D10 and newline keys).
;; RET makes a line with indent, C-RET one without, and C-o an electric newline.
;; C-y is unset; C-e is line end (keys.json).  C-S-q quits Emacs (asks before
;; losing changes).  C-g stays keyboard-quit, which aborts prompts and selections.
(global-set-key (kbd "RET") #'newline-and-indent)
(global-set-key (kbd "C-RET") #'newline)
(global-set-key (kbd "C-o") #'electric-newline-and-maybe-indent)
(global-set-key (kbd "C-S-q") #'save-buffers-kill-terminal)
(global-unset-key (kbd "C-y"))

;; Tempel snippet fields work in every mode.
(declare-function snippets/previous-field-or-undefined "snippets" ())
(declare-function snippets/next-field-or-undefined "snippets" ())
(global-set-key (kbd "M-{") #'snippets/previous-field-or-undefined)
(global-set-key (kbd "M-}") #'snippets/next-field-or-undefined)

;; Copy, cut, paste, undo, and redo use the same keys everywhere.  The former
;; C-x and C-c prefixes are gone; their commands live under C-SPC (leader.el).
(global-set-key (kbd "C-c") #'kill-ring-save)
(global-set-key (kbd "C-x") #'kill-region)
(global-set-key (kbd "C-v") #'yank)
(global-set-key (kbd "C-z") #'undo-tree-undo)
(global-set-key (kbd "C-S-z") #'undo-tree-redo)
(keymap-global-unset "C-/")
(keymap-global-unset "C-_")
(with-eval-after-load 'undo-tree
  (keymap-unset undo-tree-map "C-/" t)
  (keymap-unset undo-tree-map "C-_" t)
  (keymap-unset undo-tree-map "C-?" t))

(global-set-key (kbd "C-,") #'funcs/duplicate-line)
(global-set-key (kbd "C-M-z") 'rectangle-mark-mode)

(global-set-key (kbd "C-S-<left>")  'windmove-left)
(global-set-key (kbd "C-S-<down>")  'windmove-down)
(global-set-key (kbd "C-S-<up>")    'windmove-up)
(global-set-key (kbd "C-S-<right>") 'windmove-right)

(with-eval-after-load 'compile
  (define-key compilation-mode-map (kbd "r") #'compile)
  (with-eval-after-load 'leader
    (leader/move-c-prefix compilation-mode-map)))

;;; keys.el ends here

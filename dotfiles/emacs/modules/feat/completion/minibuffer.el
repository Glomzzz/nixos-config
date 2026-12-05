;;; minibuffer.el --- Minibuffer UI and history -*- lexical-binding: t; -*-

(require 'packages)

;; Keep the prompt predictable before layering a completion UI on top.
(packages/declare 'emacs)
(use-package emacs
  :ensure nil
  :custom
  ;; TAB cycles immediately when only a few candidates remain.
  (completion-cycle-threshold 3)
  ;; Keep hidden directories such as `.git/' visible in Vertico while still
  ;; suppressing generated-file suffixes such as `.elc' and `.o'.
  (completion-ignored-extensions
   (cl-remove-if
    (lambda (extension)
      (and (string-prefix-p "." extension)
           (string-suffix-p "/" extension)))
    completion-ignored-extensions))
  ;; Recursive minibuffers let commands such as execute-extended-command be used from a prompt.
  (enable-recursive-minibuffers t)
  ;; Prevent accidental edits to the prompt while keeping it visually distinct.
  (minibuffer-prompt-properties
   '(read-only t cursor-intangible t face minibuffer-prompt))
  ;; TAB indents the line; a completion list takes TAB for its candidate (Corfu, Vertico).
  (tab-always-indent t)
  :init
  ;; Show recursive prompt depth and hide defaults once they no longer apply.
  (minibuffer-depth-indicate-mode 1)
  (minibuffer-electric-default-mode 1)
  :hook
  ;; Activate the `cursor-intangible' prompt property configured above.
  (minibuffer-setup . cursor-intangible-mode))

;; Persist frequently used candidates and search text across daemon restarts.
(packages/declare 'savehist)
(use-package savehist
  :ensure nil
  :init
  (savehist-mode)
  :custom
  (history-delete-duplicates t)
  (history-length 1000)
  (savehist-additional-variables
   '(extended-command-history
     file-name-history
     buffer-name-history
     minibuffer-history
     vertico-repeat-history))
  (savehist-autosave-interval 60))


;; Vertico supplies a compact vertical view while leaving Emacs' completion
;; machinery and metadata intact.
(packages/declare 'vertico)
(use-package vertico
  :ensure nil
  :custom
  ;; Grow to the number of visible candidates without shrinking between input.
  (vertico-count 12)
  (vertico-cycle t)
  (vertico-resize 'grow-only)
  (vertico-scroll-margin 2)
  :init
  (vertico-mode)
  :bind
  (:map vertico-map
        ("M-?" . minibuffer-completion-help)
        ;; Accept a new filename literally, even when a candidate matches.
        ("M-RET" . vertico-exit-input)
        ("M-TAB" . minibuffer-complete)))

;; `vertico-directory' ships inside the Vertico package declared above.

(defvar vertico--total)
(declare-function vertico-next "vertico" (&optional n))
(declare-function vertico-previous "vertico" (&optional n))

;; Ctrl+Q in any minibuffer prompt (keys.json: clear and quit, state minibuffer): clear the
;; input when it has text, otherwise abort the prompt.
(defun minibuffer/clear-or-abort ()
  "Clear the minibuffer input when it has text, otherwise abort the prompt."
  (interactive)
  (if (string-empty-p (minibuffer-contents))
      (abort-recursive-edit)
    (delete-minibuffer-contents)))

(keymap-set minibuffer-local-map "C-q" #'minibuffer/clear-or-abort)

;; TAB accepts the selected Vertico candidate, and completes the input when no candidate is shown.
(defun completion/minibuffer-tab ()
  "Insert the selected Vertico candidate, or complete the input when no candidate is shown."
  (interactive)
  (if (and (bound-and-true-p vertico--total) (> vertico--total 0))
      (call-interactively #'vertico-insert)
    (call-interactively #'minibuffer-complete)))

(defun completion/vertico-rename-prompt-p ()
  "Return non-nil when the minibuffer asks for a rename destination."
  (let ((prompt (minibuffer-prompt)))
    (and prompt
         (string-match-p "\\`\\(?:Rename\\|Move\\) .* to" prompt))))

(defun completion/vertico-rename-bindings ()
  "Make RET accept typed input in rename destination prompts."
  (when (and (minibufferp)
             (bound-and-true-p vertico--input)
             (completion/vertico-rename-prompt-p)
             (current-local-map))
    (let ((map (make-sparse-keymap)))
      (set-keymap-parent map (current-local-map))
      (keymap-set map "RET" #'vertico-exit-input)
      (use-local-map map))))

(use-package vertico
  :ensure nil
  :config
  (require 'vertico-directory)
  ;; RET enters directories or accepts the selected file candidate.
  (keymap-set vertico-map "RET" #'vertico-directory-enter)
  ;; TAB runs completion/minibuffer-tab, defined above.
  (keymap-set vertico-map "TAB" #'completion/minibuffer-tab)
  (keymap-set vertico-map "DEL" #'vertico-directory-delete-char)
  (keymap-set vertico-map "M-DEL" #'vertico-directory-delete-word)
  ;; C-n and C-p keep Vertico's own keys: next-line and previous-line are remapped to vertico-next and vertico-previous.(keymap-set vertico-map "C-k" #'vertico-previous)
  ;; Run after Vertico installs its per-minibuffer map.
  (add-hook 'minibuffer-setup-hook #'completion/vertico-rename-bindings 90)
  (add-hook 'rfn-eshadow-update-overlay-hook #'vertico-directory-tidy))

;; Session repetition ships with Vertico; keep its recording and replay in
;; the public extension instead of maintaining completion state ourselves.
(use-package vertico-repeat
  :ensure nil
  :after vertico
  :hook (minibuffer-setup . vertico-repeat-save)
  :bind (("M-R" . vertico-repeat)
         :map vertico-map
         ("C-r" . vertico-repeat-select)))

;;; minibuffer.el ends here

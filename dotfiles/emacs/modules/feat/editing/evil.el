;;; evil.el --- Evil modal editing with the topic-based SPC leader -*- lexical-binding: t; -*-

(require 'packages)

;; Evil 1.15.0 reads `evil-mode-buffers' in its Normal-state post-command hook
;; but never assigns it, so every Normal-state command signals void-variable.
;; nil is the value Evil expects when no buffer is initializing.
(defvar evil-mode-buffers nil)

;; These options are read when Evil loads.  Evil-collection needs keybinding
;; integration off, and undo-tree owns the text history (see undo.el).
(setq evil-want-integration t
      evil-want-keybinding nil
      evil-undo-system 'undo-tree
      ;; Evil requires a string; an unused key keeps C-z free for undo.
      evil-toggle-key "<f20>"
      evil-want-minibuffer nil
      evil-want-C-u-scroll t
      evil-want-C-i-jump t
      ;; Insert C-u deletes back to indentation (plan step 3).
      evil-want-C-u-delete t
      ;; Evil's terminal ESC hack (evil-init-esc) replaces input-decode-map's ESC
      ;; entry with a menu-item.  kkp then cannot bind ESC C-<delete>, its setup
      ;; aborts, and kitty's CSI u keys (C-c, C-S-z, ...) stay undecoded.  kkp
      ;; already sends a bare Esc as escape, so the hack is not needed.
      evil-intercept-esc nil)

(packages/declare 'evil 'evil-collection 'evil-surround)

(use-package evil
  :ensure nil
  :demand t
  :config
  (evil-mode 1)

  ;; Normal state shows a block (Q1, evil-keys).  Visual and Motion show a line,
  ;; matching Insert's bar.  Emacs state keeps the cursor from appearance.el.
  (setq evil-normal-state-cursor 'box
        evil-visual-state-cursor '(bar . 2)
        evil-motion-state-cursor '(bar . 2))

  ;; Copy, cut, and paste use the same keys in every state (D1).
  ;; Undo and redo use C-z and C-S-z everywhere (D5, D7, D9).
  (dolist (state '(normal visual motion insert replace emacs))
    (evil-global-set-key state (kbd "C-c") #'kill-ring-save)
    (evil-global-set-key state (kbd "C-x") #'kill-region)
    (evil-global-set-key state (kbd "C-v") #'yank)
    (evil-global-set-key state (kbd "C-z") #'undo-tree-undo)
    (evil-global-set-key state (kbd "C-S-z") #'undo-tree-redo))

  ;; Remove the direct undo routes in Normal state so that C-z is the only
  ;; text-undo key.  Vim's C-v visual block moves to C-q.
  (evil-global-set-key 'normal (kbd "u") #'undefined)
  (evil-global-set-key 'normal (kbd "C-r") #'undefined)
  (evil-global-set-key 'normal (kbd "C-q") #'evil-visual-block)

  ;; Search starts only under SPC s (plan), so the Isearch starter is retired in
  ;; Normal and Visual states; Isearch keeps working in Emacs state.
  (evil-global-set-key 'normal (kbd "C-s") #'undefined)
  (evil-global-set-key 'visual (kbd "C-s") #'undefined)

  ;; Evil's Normal-state M-. is evil-repeat-pop-next, which shadows the major
  ;; mode's definition jump (M-. for xref, Typst, and others).  Drop it so M-.
  ;; falls through to the mode map.
  (keymap-unset evil-normal-state-map "M-." t)

  ;; Vim scrolling in Normal and Visual states (approved scroll keys).
  (dolist (state '(normal visual))
    (evil-global-set-key state (kbd "C-d") #'evil-scroll-down)
    (evil-global-set-key state (kbd "C-u") #'evil-scroll-up)
    (evil-global-set-key state (kbd "C-f") #'evil-scroll-page-down)
    (evil-global-set-key state (kbd "C-b") #'evil-scroll-page-up)
    (evil-global-set-key state (kbd "C-e") #'evil/scroll-line-down)
    (evil-global-set-key state (kbd "C-y") #'evil/scroll-line-up))

  ;; Vim layout for Normal, Visual, and Motion (plan step 2).  Every Meta key a
  ;; Vim state would otherwise reach through Emacs becomes undefined.  M-. and
  ;; M-, stay: typst and eglot use them in Normal state for definition jumps.
  (dolist (state '(normal visual motion))
    (dolist (key (append
                  (mapcar (lambda (c) (format "M-%c" c)) (number-sequence ?a ?z))
                  '("M-<" "M->" "M-;" "M-/" "M-SPC" "M-'" "M-#")))
      (evil-global-set-key state (kbd key) #'undefined))
    (dolist (key '("C-a" "C-k" "C-l" "C-t"))
      (evil-global-set-key state (kbd key) #'undefined))
    (evil-global-set-key state (kbd "C-j") #'evil-next-line)
    (evil-global-set-key state (kbd "C-h") #'evil-backward-char)
    ;; Paragraph motion and Tempel field keys in the Vim states (motion standard).
    (evil-global-set-key state (kbd "M-{") #'snippets/previous-field-or-undefined)
    (evil-global-set-key state (kbd "M-}") #'snippets/next-field-or-undefined)
    (evil-global-set-key state (kbd "M-j") #'evil-forward-paragraph)
    (evil-global-set-key state (kbd "M-k") #'evil-backward-paragraph))
  (dolist (key '("C-r" "C-s"))
    (evil-global-set-key 'motion (kbd key) #'undefined))

  ;; Insert state (plan step 3, decision Q1 Vim order).  Ctrl-h, j, k, l move
  ;; the cursor, M-h and M-l move by word, and every other Emacs Meta key is
  ;; undefined.  Ctrl-u deletes back to indentation (evil-want-C-u-delete).
  (dolist (key (append
                (mapcar (lambda (c) (format "M-%c" c)) (number-sequence ?a ?z))
                '("M-<" "M->" "M-;" "M-/" "M-SPC" "M-'" "M-#")))
    (evil-global-set-key 'insert (kbd key) #'undefined))
  (evil-global-set-key 'insert (kbd "M-h") #'backward-word)
  (evil-global-set-key 'insert (kbd "M-l") #'forward-word)
  (dolist (key '("C-b" "C-f" "C-s"))
    (evil-global-set-key 'insert (kbd key) #'undefined))
  (evil-global-set-key 'insert (kbd "C-h") #'evil-backward-char)
  (evil-global-set-key 'insert (kbd "C-j") #'evil-next-line)
  (evil-global-set-key 'insert (kbd "C-k") #'evil-previous-line)
  (evil-global-set-key 'insert (kbd "C-l") #'evil-forward-char)
  (evil-global-set-key 'insert (kbd "M-{") #'snippets/previous-field-or-undefined)
  (evil-global-set-key 'insert (kbd "M-}") #'snippets/next-field-or-undefined)
  (evil-global-set-key 'insert (kbd "M-j") #'evil-forward-paragraph)
  (evil-global-set-key 'insert (kbd "M-k") #'evil-backward-paragraph)

  ;; Physical Esc: clear multiple cursors first, otherwise leave a pending
  ;; Evil state.  Idle Esc does nothing else.
  (evil-global-set-key 'normal (kbd "<escape>") #'evil/escape)

  ;; C-n and C-p step matches when cursors or a PDF search are active; in
  ;; every other buffer they keep their line motion.
  (dolist (state '(normal visual insert motion))
    (evil-global-set-key state (kbd "C-n") #'evil/next-match)
    (evil-global-set-key state (kbd "C-p") #'evil/previous-match))

  ;; Terminals start in Emacs state so their own keys win.
  (evil-set-initial-state 'vterm-mode 'emacs)
  (evil-set-initial-state 'eat-mode 'emacs)
  ;; Every other mode Evil starts in Emacs state moves to Normal, so installed
  ;; packages and ones added later follow the motion standard (motion.md).
  (dolist (mode (copy-sequence evil-emacs-state-modes))
    (unless (memq mode '(vterm-mode eat-mode))
      (evil-set-initial-state mode 'normal))))

(declare-function snippets/next-field-or-undefined "snippets" ())
(declare-function snippets/previous-field-or-undefined "snippets" ())

(defun evil/escape ()
  "Clear multiple cursors if any exist, otherwise leave a pending Evil state."
  (interactive)
  (cond ((and (fboundp 'evil-mc-has-cursors-p) (evil-mc-has-cursors-p))
         (evil-mc-undo-all-cursors))
        (t (evil-force-normal-state))))

(defun evil/pdf-search-active-p ()
  "Return non-nil when a PDF search query is active in this buffer."
  (and (boundp 'pdf--query) pdf--query))

(defun evil/cursors-active-p ()
  "Return non-nil when evil-mc has extra cursors in this buffer."
  (and (fboundp 'evil-mc-has-cursors-p) (evil-mc-has-cursors-p)))

(defun evil/eldoc-popup-visible-p ()
  "Return non-nil when an Eldoc Box hover popup is showing."
  (and (bound-and-true-p eldoc-box--frame)
       (frame-live-p eldoc-box--frame)
       (frame-visible-p eldoc-box--frame)))

(defun evil/next-match ()
  "Select the next item in a focused picker, cursor, or PDF match, else move down.
Precedence: a focused completion popup, then active multiple cursors, then an
active PDF search, then ordinary line motion.  A snippet session has no
dispatch of its own: leaving its field by line motion ends it."
  (interactive)
  (cond ((and (bound-and-true-p completion-in-region-mode)
              (bound-and-true-p corfu-mode))
         (call-interactively #'corfu-next))
        ((evil/cursors-active-p)
         (call-interactively #'evil-mc-make-and-goto-next-match))
        ((and (derived-mode-p 'emureader-mode) (evil/pdf-search-active-p))
         (call-interactively #'pdf/search-forward))
        (t (call-interactively #'next-line))))

(defun evil/previous-match ()
  "Select the previous item in a focused picker, cursor, or PDF match, else move up.
Same precedence as `evil/next-match'."
  (interactive)
  (cond ((and (bound-and-true-p completion-in-region-mode)
              (bound-and-true-p corfu-mode))
         (call-interactively #'corfu-previous))
        ((evil/cursors-active-p)
         (call-interactively #'evil-mc-make-and-goto-prev-match))
        ((and (derived-mode-p 'emureader-mode) (evil/pdf-search-active-p))
         (call-interactively #'pdf/search-backward))
        (t (call-interactively #'previous-line))))

(defun evil/scroll-line-down ()
  "Scroll the Eldoc popup one line when it is showing, else scroll the buffer."
  (interactive)
  (if (evil/eldoc-popup-visible-p)
      (call-interactively #'completion/eldoc-scroll-forward)
    (call-interactively #'evil-scroll-line-down)))

(defun evil/scroll-line-up ()
  "Scroll the Eldoc popup back one line when it is showing, else the buffer."
  (interactive)
  (if (evil/eldoc-popup-visible-p)
      (call-interactively #'completion/eldoc-scroll-backward)
    (call-interactively #'evil-scroll-line-up)))

(with-eval-after-load 'undo-tree
  ;; C-/ and C-_ no longer undo; C-z does (see above).
  (keymap-unset undo-tree-map "C-/" t)
  (keymap-unset undo-tree-map "C-_" t)
  (keymap-unset undo-tree-map "C-?" t))

(use-package evil-collection
  :ensure nil
  :after evil
  :custom
  (evil-collection-setup-minibuffer nil)
  (evil-collection-want-unimpaired-p nil)
  :config
  (evil-collection-init))

(use-package evil-surround
  :ensure nil
  :after evil
  :config
  (global-evil-surround-mode 1))

(provide 'evil-config)

;;; evil.el ends here

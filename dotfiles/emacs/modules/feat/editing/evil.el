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

;; Motion keys shared with fish and the pi prompt editor: dotfiles/motion/keys.json
;; lists each motion as an action with its keys per state.  `evil/motion-commands'
;; gives the Emacs command for each action.  Completion actions have no entry here:
;; the completion modules apply them.
(defconst evil/motion-keys-file
  (expand-file-name "../../../../motion/keys.json"
                    (file-name-directory
                     (file-truename (or load-file-name buffer-file-name
                                        default-directory))))
  "The shared motion key file, dotfiles/motion/keys.json.")

(defconst evil/motion-commands
  '((char-left . evil-backward-char)
    (char-right . evil/forward-char)
    (line-down . evil-next-line)
    (line-up . evil-previous-line)
    (word-forward . evil-forward-word-begin)
    (word-backward . evil-backward-word-begin)
    (word-end . evil-forward-word-end)
    (WORD-forward . evil-forward-WORD-begin)
    (WORD-backward . evil-backward-WORD-begin)
    (WORD-end . evil-forward-WORD-end)
    (insert-word-forward . forward-word)
    (insert-word-backward . backward-word)
    (word-delete-backward . backward-kill-word)
    (ctrl-word-forward . right-word)
    (ctrl-word-backward . left-word)
    (line-start . evil-beginning-of-line)
    (first-non-blank . evil-first-non-blank)
    (line-end . evil-end-of-line)
    (paragraph-forward . evil-forward-paragraph)
    (paragraph-backward . evil-backward-paragraph)
    (buffer-start . evil-goto-first-line)
    (buffer-end . evil-goto-line)
    (half-page-down . evil-scroll-down)
    (half-page-up . evil-scroll-up)
    (page-down . evil-scroll-page-down)
    (page-up . evil-scroll-page-up)
    (line-scroll-down . evil/scroll-line-down)
    (line-scroll-up . evil/scroll-line-up)
    (jump-back . evil-jump-backward)
    (jump-forward . evil-jump-forward)
    (screen-top . evil-window-top)
    (screen-middle . evil-window-middle)
    (screen-bottom . evil-window-bottom)
    (match-bracket . evil-jump-item)
    (quit . kill-current-buffer))
  "The Emacs command for each motion action in `evil/motion-keys-file'.")

(declare-function evil-forward-char "evil-commands" (&optional count))

(defun evil/forward-char (&optional count)
  "Move right COUNT characters.
In Insert state the cursor may move past the last character, as the right arrow does
(`right-char').  In Visual state it stops on the last character, as Vim does, although
Evil's own motion goes one past it.  Elsewhere this is `evil-forward-char'."
  (interactive "p")
  (let ((count (or count 1)))
    (cond ((eq evil-state 'insert) (right-char count))
          ((eq evil-state 'visual)
           (evil-forward-char count)
           (when (and (eolp) (not (bolp))) (backward-char)))
          (t (evil-forward-char count)))))

(defconst evil/emacs-state-motion-keys
  '(("C-h" . evil-backward-char)
    ("C-j" . evil-next-line)
    ("C-k" . evil-previous-line)
    ("C-l" . evil-forward-char)
    ("M-h" . evil-backward-word-begin)
    ("M-l" . evil-forward-word-begin)
    ("M-j" . evil-forward-paragraph)
    ("M-k" . evil-backward-paragraph))
  "Vim motion keys bound in Emacs state, which otherwise keeps Emacs keys.
vterm keeps its shell keys through an overriding map (process/terminal.el).")

(defconst evil/motion-skipped-states
  '((quit . (insert)))
  "States where an action's keys stay as Emacs keys.  Ctrl+Q is quit in the pi prompt's Insert
 mode, but Emacs Insert keeps `quoted-insert' on it.")

(defun evil/motion-key-bound-p (action state)
  "Non-nil when ACTION's keys bind in STATE, see `evil/motion-skipped-states'."
  (not (memq state (cdr (assq action evil/motion-skipped-states)))))

(defun evil/read-motion-keys ()
  "Return the actions in `evil/motion-keys-file'.
Each entry is (ACTION . ((STATE . KEYS) ...)), with symbols for names and lists
of key strings for KEYS."
  (with-temp-buffer
    (insert-file-contents evil/motion-keys-file)
    (cdr (assq 'actions (json-parse-buffer :object-type 'alist :array-type 'list)))))

;; Only Insert rests after the last character.  Evil's `evil-end-of-line' stops on it in Normal
;; and Motion, and in Visual it goes one past, so Visual backs up onto the last character.
(defconst evil/motion-state-commands
  '((insert . ((line-end . evil/insert-line-end)))
    (visual . ((line-end . evil/visual-line-end))))
  "Per-state commands for motion actions whose state needs a different command from Normal.")

(defun evil/insert-line-end ()
  "Move to the end of the line, after its last character."
  (interactive)
  (end-of-line))

(defun evil/visual-line-end ()
  "Move to the last character of the line in Visual state, not past it."
  (interactive)
  (goto-char (max (line-beginning-position) (1- (line-end-position)))))

;; Without :keep-visual, Evil expands the selection before a command and contracts it after,
;; which moves the cursor back one more character.  Mark it as a motion so it does not.
(with-eval-after-load 'evil
  (evil-set-command-property 'evil/visual-line-end :keep-visual t))

(defun evil/apply-motion-keys ()
  "Bind each Vim-state motion key in `evil/motion-keys-file' to its command."
  (dolist (action (evil/read-motion-keys))
    (let ((command (cdr (assq (car action) evil/motion-commands))))
      (when command
        (dolist (state-keys (cdr action))
          (when (and (memq (car state-keys) '(normal visual motion insert))
                     (evil/motion-key-bound-p (car action) (car state-keys)))
            (let ((bound (or (cdr (assq (car action)
                                        (cdr (assq (car state-keys) evil/motion-state-commands))))
                             command)))
              (dolist (key (cdr state-keys))
                (evil-global-set-key (car state-keys) (kbd key) bound)))))))))

(use-package evil
  :ensure nil
  :demand t
  :config
  (evil-mode 1)

  ;; Normal and Visual states show a block (Q1 and Visual, evil-keys).  Motion shows a line,
  ;; matching Insert's bar.  Emacs state keeps the cursor from appearance.el.
  (setq evil-normal-state-cursor 'box
        evil-visual-state-cursor 'box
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
  ;; text-undo key.
  (evil-global-set-key 'normal (kbd "u") #'undefined)
  (evil-global-set-key 'normal (kbd "C-r") #'undefined)
  ;; Vim's C-v visual block moves to C-S-v (GUI frames; kitty takes C-S-v as paste in a
  ;; terminal).  C-q (quit) comes from keys.json, through evil/motion-commands.
  (dolist (state '(normal visual))
    (evil-global-set-key state (kbd "C-S-v") #'evil-visual-block))

  ;; Search starts only under SPC s (plan), so the Isearch starter is retired in
  ;; Normal and Visual states; Isearch keeps working in Emacs state.
  (evil-global-set-key 'normal (kbd "C-s") #'undefined)
  (evil-global-set-key 'visual (kbd "C-s") #'undefined)

  ;; Evil's Normal-state M-. is evil-repeat-pop-next, which shadows the major
  ;; mode's definition jump (M-. for xref, Typst, and others).  Drop it so M-.
  ;; falls through to the mode map.
  (keymap-unset evil-normal-state-map "M-." t)

  ;; Vim layout for Normal, Visual, and Motion (plan step 2).  Every Meta key a
  ;; Vim state would otherwise reach through Emacs becomes undefined.  M-. and
  ;; M-, stay: typst and eglot use them in Normal state for definition jumps.
  (dolist (state '(normal visual motion))
    (dolist (key (append
                  (mapcar (lambda (c) (format "M-%c" c)) (number-sequence ?a ?z))
                  '("M-<" "M->" "M-;" "M-/" "M-SPC" "M-'" "M-#")))
      (evil-global-set-key state (kbd key) #'undefined))
    (dolist (key '("C-a" "C-t"))
      (evil-global-set-key state (kbd key) #'undefined))
    ;; Tempel field keys in the Vim states (motion standard).  Motion keys come
    ;; from `evil/apply-motion-keys', after the Insert policy below.
    (evil-global-set-key state (kbd "M-{") #'snippets/previous-field-or-undefined)
    (evil-global-set-key state (kbd "M-}") #'snippets/next-field-or-undefined))
  (dolist (key '("C-r" "C-s"))
    (evil-global-set-key 'motion (kbd key) #'undefined))

  ;; Insert state (plan step 3, decision Q1 Vim order).  Ctrl-h, j, k, l move
  ;; the cursor, M-h and M-l move by word, and every other Emacs Meta key is
  ;; undefined.  Ctrl-u deletes back to indentation (evil-want-C-u-delete).
  (dolist (key (append
                (mapcar (lambda (c) (format "M-%c" c)) (number-sequence ?a ?z))
                '("M-<" "M->" "M-;" "M-/" "M-SPC" "M-'" "M-#")))
    (evil-global-set-key 'insert (kbd key) #'undefined))
  (dolist (key '("C-b" "C-f" "C-s"))
    (evil-global-set-key 'insert (kbd key) #'undefined))
  (evil-global-set-key 'insert (kbd "M-{") #'snippets/previous-field-or-undefined)
  (evil-global-set-key 'insert (kbd "M-}") #'snippets/next-field-or-undefined)
  ;; Motion keys for the Vim states, from the shared file (after the policy above).
  (evil/apply-motion-keys)

  ;; Emacs state (Q2, evil-keys): the Vim motion keys replace the Emacs keys here.
  ;; vterm keeps its shell keys through an overriding map (process/terminal.el).
  (dolist (entry evil/emacs-state-motion-keys)
    (evil-global-set-key 'emacs (kbd (car entry)) (cdr entry)))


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

;; Image view: evil-collection binds SPC to image-scroll-up in Normal state,
;; which hid the leader (SPC f u, SPC SPC).  Unbind it there so the leader
;; works; q still closes the image.
(with-eval-after-load 'image-mode
  (with-eval-after-load 'evil
    (evil-define-key* 'normal image-mode-map (kbd "SPC") nil)))

(use-package evil-surround
  :ensure nil
  :after evil
  :config
  (global-evil-surround-mode 1))

(provide 'evil-config)

;;; evil.el ends here

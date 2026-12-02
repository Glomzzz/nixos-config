;;; evil-tests.el --- Evil keymap contract -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'evil)

(defun config-test/normal-key (keys &optional mode)
  "Return the command KEYS runs in a Normal-state buffer of MODE.
MODE is a major-mode function and defaults to `text-mode'.  Eglot is not
started, so no language server is needed."
  (with-temp-buffer
    (cl-letf (((symbol-function 'eglot-ensure) #'ignore))
      (funcall (or mode #'text-mode)))
    (evil-local-mode 1)
    (evil-normal-state)
    (key-binding (kbd keys))))

(ert-deftest config-test/evil-mode-buffers-is-defined ()
  (should (boundp 'evil-mode-buffers))
  (should-not (evil-initializing-p (get-buffer-create " *evil-init-probe*"))))

(ert-deftest config-test/evil-copy-cut-paste-in-every-state ()
  (dolist (state '(normal visual insert emacs))
    (with-temp-buffer
      (evil-local-mode 1)
      (funcall (intern (format "evil-%s-state" state)))
      (should (eq (key-binding (kbd "C-c")) #'kill-ring-save))
      (should (eq (key-binding (kbd "C-x")) #'kill-region))
      (should (eq (key-binding (kbd "C-v")) #'yank)))))

(ert-deftest config-test/evil-undo-and-redo-keys ()
  (dolist (state '(normal visual insert))
    (with-temp-buffer
      (evil-local-mode 1)
      (funcall (intern (format "evil-%s-state" state)))
      (should (eq (key-binding (kbd "C-z")) #'undo-tree-undo))
      (should (eq (key-binding (kbd "C-S-z")) #'undo-tree-redo))))
  (should-not (eq (config-test/normal-key "C-/") #'undo-tree-undo)))

(ert-deftest config-test/evil-scroll-and-match-keys ()
  (should (eq (config-test/normal-key "C-d") #'evil-scroll-down))
  (should (eq (config-test/normal-key "C-u") #'evil-scroll-up))
  (should (eq (config-test/normal-key "C-f") #'evil-scroll-page-down))
  (should (eq (config-test/normal-key "C-b") #'evil-scroll-page-up))
  (should (eq (config-test/normal-key "C-e") #'evil/scroll-line-down))
  (should (eq (config-test/normal-key "C-y") #'evil/scroll-line-up))
  (should (eq (config-test/normal-key "C-v") #'yank))
  (should (eq (config-test/normal-key "C-n") #'evil/next-match))
  (should (eq (config-test/normal-key "C-p") #'evil/previous-match))
  (should (eq (config-test/normal-key "C-s") 'undefined))
  (should-not (eq (config-test/normal-key "M-.") #'evil-repeat-pop-next)))

(ert-deftest config-test/evil-leader-groups-are-bound ()
  (dolist (entry '(("SPC b b" . consult-buffer)
                   ("SPC b r" . hydra-buffers/body)
                   ("SPC f f" . find-file)
                   ("SPC f s" . save-buffer)
                   ("SPC f r" . consult-recent-file)
                   ("SPC f u" . dired-jump)
                   ("SPC m m" . consult-bookmark)
                   ("SPC j l" . majutsu-log)
                   ("SPC j d" . majutsu-dispatch)
                   ("SPC s s" . leader/search-start)
                   ("SPC s f" . fff/grep)
                   ("SPC s F" . fff-find-file)
                   ("SPC g l" . consult-line)
                   ("SPC g d" . eglot-ui/peek-definition)
                   ("SPC g E j" . next-error)
                   ("SPC c a" . eglot-code-actions)
                   ("SPC c R" . eglot-rename)
                   ("SPC C r" . compile)
                   ("SPC C s" . kill-compilation)
                   ("SPC M a" . evil-mc-make-all-cursors)
                   ("SPC h c" . consult-complex-command)
                   ("SPC h i" . info)
                   ("SPC u u" . undo-tree-visualize)
                   ("SPC /" . vterm-other-window)
                   ("SPC t d" . task-dashboard)
                   ("SPC '" . mu4e)
                   ("SPC O c" . org-capture)
                   ("SPC P" . hydra-profiler/body)
                   ("SPC d" . hydra-dape/body)
                   ("SPC w" . hydra-window/body)
                   ("SPC W" . hydra-workspaces/body)))
    (should (eq (config-test/normal-key (car entry)) (cdr entry))))
  (should-not (config-test/normal-key "SPC a"))
  (should-not (config-test/normal-key "SPC T")))

(ert-deftest config-test/evil-mode-local-keys-and-c-copy ()
  (should (eq (config-test/normal-key "SPC , b" 'markdown-mode) #'markdown-insert-bold))
  (should (eq (config-test/normal-key "SPC , b" 'org-mode) #'org/emphasize-bold))
  (should (eq (config-test/normal-key "SPC C v" 'markdown-mode) #'markdown-live-preview-mode))
  (should (eq (config-test/normal-key "SPC , C-t" 'org-mode) #'org-todo))
  (should (eq (config-test/normal-key "SPC , -" 'org-mode) #'org-priority-down))
  (should (eq (config-test/normal-key "SPC , C--" 'org-mode) #'org-ctrl-c-minus))
  (should (eq (config-test/normal-key "C-c" 'org-mode) #'kill-ring-save))
  (should (eq (config-test/normal-key "C-c" 'markdown-mode) #'kill-ring-save)))

(ert-deftest config-test/evil-vim-scroll-moves-point-and-window ()
  (save-window-excursion
    (with-temp-buffer
      (dotimes (i 200) (insert (format "line %d\n" i)))
      (switch-to-buffer (current-buffer))
      (evil-local-mode 1)
      (evil-normal-state)
      (goto-char (point-min))
      (execute-kbd-macro (kbd "C-d"))
      (should (> (line-number-at-pos) 1))
      (goto-char (point-min))
      (execute-kbd-macro (kbd "C-f"))
      (should (> (line-number-at-pos) 10))
      (set-window-start (selected-window) 1)
      (execute-kbd-macro (kbd "C-e"))
      (should (> (line-number-at-pos (window-start)) 1)))))

(ert-deftest config-test/evil-vterm-keeps-interrupt-and-shell-keys ()
  (skip-unless (require 'vterm nil t))
  (with-temp-buffer
    (vterm-mode)
    (evil-local-mode 1)
    (dolist (state '(emacs insert))
      (funcall (intern (format "evil-%s-state" state)))
      (should (eq (key-binding (kbd "C-c")) #'vterm/copy-or-interrupt))
      (should (eq (key-binding (kbd "C-x")) #'vterm-send-C-x))
      (should (eq (key-binding (kbd "C-v")) #'vterm-yank))
      (should (eq (key-binding (kbd "C-z")) #'vterm/send-ctrl-z)))))

(ert-deftest config-test/evil-leaves-terminal-escape-to-kkp ()
  ;; A menu-item for ESC in input-decode-map stops kkp from binding ESC C-<delete>.
  (should-not evil-intercept-esc)
  (let ((esc (lookup-key input-decode-map [?\e])))
    (should-not (and (consp esc) (eq (car esc) 'menu-item)))))

(defconst config-test/vim-states '(normal visual motion insert)
  "Evil states whose keys follow the Vim layout.")

(defconst config-test/audited-keys
  (append
   (mapcar (lambda (c) (format "M-%c" c)) (number-sequence ?a ?z))
   '("M-<" "M->" "M-{" "M-}" "M-." "M-," "M-;" "M-/" "M-SPC" "M-'" "M-#")
   '("C-a" "C-b" "C-d" "C-e" "C-f" "C-g" "C-h" "C-j" "C-k" "C-l" "C-n"
     "C-o" "C-p" "C-r" "C-s" "C-t" "C-u" "C-w" "C-y" "C-c" "C-x" "C-v"
     "C-z" "C-S-z"))
  "Keys the Vim states must not leave bound to Emacs commands.")

(defconst config-test/approved-emacs-keys
  '(("C-c" . kill-ring-save) ("C-x" . kill-region) ("C-v" . yank)
    ("C-z" . undo-tree-undo) ("C-S-z" . undo-tree-redo)
    ("C-g" . keyboard-quit) ("M-." . xref-find-definitions)
    ("M-," . xref-go-back)
    ("M-{" . snippets/previous-field-or-undefined)
    ("M-}" . snippets/next-field-or-undefined))
  "Emacs commands the Vim states keep, by key.")

(defun config-test/vim-state-key (state keys)
  "Return the command KEYS runs in a buffer in Evil STATE."
  (with-temp-buffer
    (text-mode)
    (evil-local-mode 1)
    (funcall (intern (format "evil-%s-state" state)))
    (key-binding (kbd keys))))

(defun config-test/vim-state-leaks ()
  "Return (STATE KEYS COMMAND) for each Emacs binding a Vim state reaches."
  (let (leaks)
    (dolist (state config-test/vim-states)
      (dolist (keys config-test/audited-keys)
        (let ((binding (config-test/vim-state-key state keys)))
          (unless (or (null binding)
                      (eq binding 'undefined)
                      (and (symbolp binding)
                           (string-prefix-p "evil" (symbol-name binding)))
                      (eq binding
                          (cdr (assoc keys config-test/approved-emacs-keys)))
                      (and (eq state 'insert)
                           (eq binding
                               (cdr (assoc keys config-test/insert-word-keys))))
                      (and (equal keys "C-w") (keymapp binding)))
            (push (list state keys binding) leaks)))))
    (nreverse leaks)))

(ert-deftest config-test/vim-states-keep-no-emacs-keys ()
  "Vim states bind no audited key to an Emacs command."
  (should (null (config-test/vim-state-leaks))))

(ert-deftest config-test/vim-layout-keys-are-reachable ()
  (should (eq (config-test/normal-key "gU") #'evil-upcase))
  (should (eq (config-test/normal-key "gu") #'evil-downcase))
  (should (eq (config-test/normal-key "g~") #'evil-invert-case))
  (should (eq (config-test/normal-key "gq") #'evil-fill-and-move))
  (should (eq (config-test/normal-key "C-h") #'evil-backward-char))
  (should (eq (config-test/normal-key "C-j") #'evil-next-line))
  (should (eq (config-test/normal-key "<f1>") #'help-command))
  (should (eq (config-test/normal-key "M-l") #'evil-forward-word-begin))
  (should (eq (config-test/normal-key "SPC SPC") #'execute-extended-command))
  (should (eq (config-test/normal-key "M-x") 'undefined)))

(defconst config-test/insert-word-keys
  '(("M-h" . backward-word) ("M-l" . forward-word))
  "Word motion the Insert state keeps from Emacs (Q1, Vim order).")

(ert-deftest config-test/insert-keys-follow-the-vim-layout ()
  (should (eq (config-test/vim-state-key 'insert "C-h") #'evil-backward-char))
  (should (eq (config-test/vim-state-key 'insert "C-j") #'evil-next-line))
  (should (eq (config-test/vim-state-key 'insert "C-k") #'evil-previous-line))
  (should (eq (config-test/vim-state-key 'insert "C-l") #'evil/forward-char))
  (should (eq (config-test/vim-state-key 'insert "C-u")
              #'evil-delete-back-to-indentation))
  (should (eq (config-test/vim-state-key 'insert "M-w") 'undefined))
  (should (eq (config-test/vim-state-key 'insert "M-<backspace>") #'backward-kill-word))
  (should (eq (config-test/vim-state-key 'insert "C-s") 'undefined))
  (should (eq (config-test/vim-state-key 'normal "M-h") #'evil-backward-word-begin)))

(ert-deftest config-test/vim-states-bind-ctrl-and-meta-hjkl ()
  "C-h, C-j, C-k, C-l and M-h, M-j, M-k, M-l move in Normal, Visual, and Motion."
  (dolist (state '(normal visual motion))
    (should (eq (config-test/vim-state-key state "C-h") #'evil-backward-char))
    (should (eq (config-test/vim-state-key state "C-j") #'evil-next-line))
    (should (eq (config-test/vim-state-key state "C-k") #'evil-previous-line))
    (should (eq (config-test/vim-state-key state "C-l") #'evil/forward-char))
    (should (eq (config-test/vim-state-key state "M-h") #'evil-backward-word-begin))
    (should (eq (config-test/vim-state-key state "M-l") #'evil-forward-word-begin))
    (should (eq (config-test/vim-state-key state "M-j") #'evil-forward-paragraph))
    (should (eq (config-test/vim-state-key state "M-k") #'evil-backward-paragraph))))

(ert-deftest config-test/emacs-state-uses-vim-ctrl-and-meta-hjkl ()
  "Emacs state binds C-h, C-j, C-k, C-l, M-h, M-l, M-j, and M-k to the Vim motions."
  (should (eq (config-test/vim-state-key 'emacs "C-h") #'evil-backward-char))
  (should (eq (config-test/vim-state-key 'emacs "C-j") #'evil-next-line))
  (should (eq (config-test/vim-state-key 'emacs "C-k") #'evil-previous-line))
  (should (eq (config-test/vim-state-key 'emacs "C-l") #'evil-forward-char))
  (should (eq (config-test/vim-state-key 'emacs "M-h") #'evil-backward-word-begin))
  (should (eq (config-test/vim-state-key 'emacs "M-l") #'evil-forward-word-begin))
  (should (eq (config-test/vim-state-key 'emacs "M-j") #'evil-forward-paragraph))
  (should (eq (config-test/vim-state-key 'emacs "M-k") #'evil-backward-paragraph)))

(ert-deftest config-test/vterm-keeps-shell-keys-in-emacs-state ()
  "In Emacs state, vterm's own map keeps the shell keys; C-h stays help."
  ;; Starts a real shell, so it runs only when asked: CONFIG_TEST_TERMINAL=1.
  (skip-unless (getenv "CONFIG_TEST_TERMINAL"))
  (require 'vterm)
  (let ((buffer (generate-new-buffer " *vterm-key-test*"))
        (kill-buffer-query-functions nil))
    (unwind-protect
        (with-current-buffer buffer
          (vterm-mode)
          (evil-emacs-state)
          (should (eq (key-binding (kbd "C-j")) #'vterm--self-insert))
          (should (eq (key-binding (kbd "C-k")) #'vterm--self-insert))
          (should (eq (key-binding (kbd "M-h")) #'vterm--self-insert-meta))
          (should (eq (key-binding (kbd "M-l")) #'vterm--self-insert-meta))
          (should (eq (key-binding (kbd "C-l")) #'vterm-clear))
          (should (eq (key-binding (kbd "C-h")) #'help-command))
          (should (eq (key-binding (kbd "C-c")) #'vterm/copy-or-interrupt)))
      (when-let ((process (get-buffer-process buffer)))
        (set-process-query-on-exit-flag process nil))
      (kill-buffer buffer))))

(ert-deftest config-test/visual-cursor-stops-on-last-character ()
  "Visual state keeps the cursor on the last character, as Normal state does."
  (with-temp-buffer
    (evil-local-mode 1)
    (insert "abc")
    (evil-normal-state)
    (goto-char 3)
    (ignore-errors (funcall (key-binding (kbd "l"))))
    (should (= (point) 3))
    (evil-visual-state)
    (goto-char 3)
    (ignore-errors (funcall (key-binding (kbd "l"))))
    (should (= (point) 3))
    (evil-normal-state)
    (should-not (local-variable-p 'evil-move-beyond-eol))))

(ert-deftest config-test/insert-c-l-moves-past-the-last-character ()
  "C-l moves right in Insert state past the last character, as the right arrow does."
  (with-temp-buffer
    (evil-local-mode 1)
    (insert "abc")
    (evil-insert-state)
    (goto-char 3)
    (funcall (key-binding (kbd "C-l")))
    (should (= (point) 4))
    (goto-char 3)
    (funcall (key-binding (kbd "<right>")))
    (should (= (point) 4))))

(ert-deftest config-test/insert-meta-h-and-l-move-by-word ()
  (with-temp-buffer
    (evil-local-mode 1)
    (evil-insert-state)
    (insert "one two")
    (funcall (key-binding (kbd "M-h")))
    (should (= (point) 5))
    (funcall (key-binding (kbd "M-l")))
    (should (= (point) 8))))

(ert-deftest config-test/pdf-and-dirvish-use-vim-keys ()
  ;; Needs both features loaded; requiring them here would change the state
  ;; the PDF lazy-load tests check, so this only runs when they are loaded.
  (skip-unless (and (boundp 'dirvish-mode-map) (boundp 'emureader-mode-map)))
  (let ((dirvish (evil-get-auxiliary-keymap dirvish-mode-map 'normal))
        (pdf (evil-get-auxiliary-keymap emureader-mode-map 'normal)))
    (should (keymapp dirvish))
    (should (keymapp pdf))
    (should (eq (lookup-key dirvish (kbd "C-o")) #'dirvish-history-go-backward))
    (should (eq (lookup-key dirvish (kbd "C-i")) #'dirvish-history-go-forward))
    (should (eq (lookup-key pdf (kbd "w")) #'pdf/select-forward-word))
    (should (eq (lookup-key pdf (kbd "y")) #'pdf/select-copy))
    (should (eq (lookup-key pdf (kbd "C-o")) #'pdf/history-back))
    (should-not (lookup-key emureader-mode-map (kbd "M-f")))))

(ert-deftest config-test/dired-h-and-l-move-between-folders ()
  "In dired, h goes to the parent folder and l opens the row; text keeps Vim h and l."
  (require 'dired)
  (should (eq (config-test/normal-key "h" 'dired-mode) #'dired-up-directory))
  (should (eq (config-test/normal-key "l" 'dired-mode) #'dired-find-file))
  (should (eq (config-test/normal-key "^" 'dired-mode) #'dired-up-directory))
  (should (eq (config-test/normal-key "h") #'evil-backward-char))
  (should (eq (config-test/normal-key "l") #'evil/forward-char)))

(ert-deftest config-test/image-view-keeps-space-for-the-leader ()
  "In image view SPC is the leader, not image-scroll-up; q still closes the image."
  (require 'image-mode)
  (should-not (lookup-key (evil-get-auxiliary-keymap image-mode-map 'normal)
                          (kbd "SPC")))
  (should (eq (lookup-key image-mode-map (kbd "q")) #'quit-window)))

(ert-deftest config-test/c-q-kills-buffer-and-c-S-v-starts-visual-block ()
  "C-q kills the current buffer in the Vim states; C-S-v starts visual block."
  (dolist (state '(normal visual motion))
    (should (eq (config-test/vim-state-key state "C-q") #'kill-current-buffer)))
  (dolist (state '(normal visual))
    (should (eq (config-test/vim-state-key state "C-S-v") #'evil-visual-block))))

(ert-deftest config-test/line-start-and-end-on-ctrl-shift-h-and-l ()
  "C-S-h goes to line start and C-S-l to line end in the Vim states."
  (dolist (state '(normal visual motion insert))
    (should (eq (config-test/vim-state-key state "C-S-h") #'evil-beginning-of-line)))
  (dolist (state '(normal motion))
    (should (eq (config-test/vim-state-key state "C-S-l") #'evil-end-of-line)))
  (should (eq (config-test/vim-state-key 'visual "C-S-l") #'evil/visual-line-end))
  (should (eq (config-test/vim-state-key 'insert "C-S-l") #'evil/insert-line-end)))

(ert-deftest config-test/c-S-l-in-visual-stops-on-the-last-character ()
  "In Visual, C-S-l stops on the last character, as a real key press does."
  (save-window-excursion
    (with-temp-buffer
      (switch-to-buffer (current-buffer))
      (evil-local-mode 1)
      (insert "abc")
      (goto-char (point-min))
      (evil-normal-state)
      (execute-kbd-macro "v")
      (execute-kbd-macro (vector (event-convert-list '(control shift ?l))))
      (should (eq evil-state 'visual))
      (should (= (current-column) 2))
      (should-not (eolp)))))

(ert-deftest config-test/c-S-l-in-insert-goes-after-the-last-character ()
  "In Insert, C-S-l moves past the last character; Normal and Visual stop on it."
  (with-temp-buffer
    (evil-local-mode 1)
    (insert "abc")
    (goto-char (point-min))
    (evil-insert-state)
    (funcall (config-test/vim-state-key 'insert "C-S-l"))
    (should (= (current-column) 3))
    (should (eolp))))

(ert-deftest config-test/evil-state-cursor-shapes ()
  (should (equal evil-motion-state-cursor '(bar . 2)))
  (should (equal evil-insert-state-cursor '(bar . 2)))
  ;; Normal and Visual are blocks; Motion and Insert are bars (Q1, evil-keys).
  (should (eq evil-normal-state-cursor 'box))
  (should (eq evil-visual-state-cursor 'box))
  (should-not evil-emacs-state-cursor))

(defconst config-test/paragraph-keys
  '(("M-j" . evil-forward-paragraph) ("M-k" . evil-backward-paragraph))
  "Paragraph motion on M-j and M-k in the Vim states.")

(defconst config-test/snippet-field-keys
  '(("M-{" . snippets/previous-field-or-undefined)
    ("M-}" . snippets/next-field-or-undefined))
  "Tempel field keys the Vim states dispatch on: fields in a snippet, else undefined.")

(ert-deftest config-test/vim-states-paragraph-keys ()
  "M-j and M-k move by paragraph in every Vim state."
  (dolist (state config-test/vim-states)
    (dolist (pair config-test/paragraph-keys)
      (should (eq (config-test/vim-state-key state (car pair)) (cdr pair))))))

(ert-deftest config-test/vim-states-bind-meta-braces-to-snippet-fields ()
  "M-{ and M-} in the Vim states dispatch to Tempel fields, not Emacs paragraphs."
  (dolist (state config-test/vim-states)
    (dolist (pair config-test/snippet-field-keys)
      (should (eq (config-test/vim-state-key state (car pair)) (cdr pair))))))

(ert-deftest config-test/meta-braces-are-inert-outside-snippets ()
  "Outside a snippet, M-{ and M-} leave point where it is in every Vim state."
  (dolist (state config-test/vim-states)
    (with-temp-buffer
      (text-mode)
      (evil-local-mode 1)
      (funcall (intern (format "evil-%s-state" state)))
      (insert "one two")
      (goto-char 4)
      (dolist (key '("M-}" "M-{"))
        (funcall (key-binding (kbd key)))
        (should (= (point) 4))))))

(ert-deftest config-test/snippet-fields-move-with-meta-braces-in-vim-states ()
  "During a Tempel snippet, M-} and M-{ move between fields in every Vim state."
  (dolist (state config-test/vim-states)
    (with-temp-buffer
      (text-mode)
      (evil-local-mode 1)
      (funcall (intern (format "evil-%s-state" state)))
      (unwind-protect
          (progn
            (tempel-insert '("(" (p "x") (p "y") ")"))
            (should (bound-and-true-p tempel--active))
            (let ((first (point)))
              (funcall (key-binding (kbd "M-}")))
              (should (> (point) first))
              (funcall (key-binding (kbd "M-{")))
              (should (= (point) first))
              (should (bound-and-true-p tempel--active))))
        (ignore-errors (tempel-done t))))))

(ert-deftest config-test/meta-j-and-k-move-by-paragraph-in-normal ()
  "M-j moves to a blank line and M-k moves back, in Normal state."
  (with-temp-buffer
    (text-mode)
    (evil-local-mode 1)
    (evil-normal-state)
    (insert "a\n\nb\n\nc")
    (goto-char (point-min))
    (funcall (key-binding (kbd "M-j")))
    (should (looking-at "^$"))
    (funcall (key-binding (kbd "M-k")))
    (should (= (point) (point-min)))))

(ert-deftest config-test/former-emacs-state-modes-start-in-normal ()
  "Modes Evil started in Emacs state now start in Normal, except terminals."
  (should (eq (evil-initial-state 'magit-status-mode 'emacs) 'normal))
  (should (eq (evil-initial-state 'org-agenda-mode 'emacs) 'normal))
  (should (eq (evil-initial-state 'pdf-view-mode 'emacs) 'normal))
  (should (null (seq-remove (lambda (m) (memq m '(vterm-mode eat-mode)))
                            evil-emacs-state-modes))))

(ert-deftest config-test/terminal-modes-start-in-emacs-state ()
  "Terminal buffers keep Emacs state, so their own keys reach the shell."
  (should (eq (evil-initial-state 'vterm-mode 'normal) 'emacs))
  (should (eq (evil-initial-state 'eat-mode 'normal) 'emacs)))

(ert-deftest config-test/uncovered-modes-keep-their-keys-in-normal ()
  "Installed modes evil-collection does not cover keep their own keys in Normal."
  (dolist (entry '((5x5 5x5-mode-map) (blackbox blackbox-mode-map)
                   (bookmark bookmark-edit-annotation-mode-map)
                   (bubbles bubbles-mode-map) (simple completion-list-mode-map)
                   (dunnet dun-mode-map) (gdb-mi gdb-breakpoints-mode-map)
                   (gdb-mi gdb-disassembly-mode-map) (gdb-mi gdb-frames-mode-map)
                   (gdb-mi gdb-locals-mode-map) (gdb-mi gdb-memory-mode-map)
                   (gdb-mi gdb-registers-mode-map) (gdb-mi gdb-threads-mode-map)
                   (gomoku gomoku-mode-map) (mh-e mh-folder-mode-map)
                   (mpuz mpuz-mode-map) (solitaire solitaire-mode-map)))
    (require (car entry) nil t)
    (should (eq (lookup-key (symbol-value (cadr entry)) [override-state]) 'normal))))

(ert-deftest config-test/ediff-meta-buffer-keeps-its-keys-in-normal ()
  "The ediff meta buffer's map gets the Normal override from its setup hook."
  (require 'ediff-mult nil t)
  (let ((ediff-meta-buffer-map (make-sparse-keymap)))
    (run-hooks 'ediff-meta-buffer-keymap-setup-hook)
    (should (eq (lookup-key ediff-meta-buffer-map [override-state]) 'normal))))

(ert-deftest config-test/motion-keys-match-the-shared-file ()
  "Each Vim-state key in dotfiles/motion/keys.json runs its action's Emacs command."
  (should (>= (length (evil/read-motion-keys)) 30))
  (dolist (action (evil/read-motion-keys))
    (let ((command (cdr (assq (car action) evil/motion-commands))))
      (when command
        (dolist (state-keys (cdr action))
          (when (and (memq (car state-keys) config-test/vim-states)
                     (evil/motion-key-bound-p (car action) (car state-keys)))
            (dolist (key (cdr state-keys))
              (should (eq (config-test/vim-state-key (car state-keys) key)
                          (or (cdr (assq (car action)
                                         (cdr (assq (car state-keys) evil/motion-state-commands))))
                              command))))))))))

(ert-deftest config-test/quit-key-stays-out-of-emacs-insert ()
  "Ctrl+Q is Emacs quoted-insert in Insert, not kill-current-buffer."
  (should-not (eq (config-test/vim-state-key 'insert "C-q") #'kill-current-buffer)))

(provide 'evil-tests)
;;; evil-tests.el ends here

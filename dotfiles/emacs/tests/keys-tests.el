;;; keys-tests.el --- Global keys, the C-SPC leader, and mode keys -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(defun config-test/global-key (key)
  "Return the global binding of KEY, a key string."
  (lookup-key global-map (kbd key)))

(defun config-test/normal-key (key &optional mode)
  "Return KEY's binding in MODE's map, falling back to the global map.
A leading SPC means the leader, C-SPC.  A key that binds nothing gives nil,
not the length of the prefix that matched."
  (let* ((sequence (kbd (replace-regexp-in-string "\\`SPC" "C-SPC" key)))
         (mode-map (and mode (symbol-value (intern (format "%s-map" mode)))))
         (mode-binding (and mode-map (lookup-key mode-map sequence)))
         (binding (if (or (null mode-binding) (numberp mode-binding))
                      (lookup-key global-map sequence)
                    mode-binding)))
    (cond ((numberp binding) nil)
          ((and binding (symbolp binding) (command-remapping binding)))
          (t binding))))

(ert-deftest config-test/shared-motion-keys-bind-their-commands ()
  "Every default key in dotfiles/motion/keys.json runs the command keys.el names."
  (dolist (action (keys/read-motion-file))
    (let ((command (cdr (assq (car action) keys/motion-commands)))
          (keys (cdr (assq 'default (cdr action)))))
      (when command
        (dolist (key keys)
          (should (eq (config-test/global-key key) command)))))))

(ert-deftest config-test/shared-file-has-only-default-and-completion-states ()
  "The shared key file has one default state and the completion list state."
  (dolist (action (keys/read-motion-file))
    (dolist (state (cdr action))
      (should (memq (car state) '(default completion))))))

(ert-deftest config-test/char-and-line-motion-keys ()
  "C-h, C-j, C-k and C-l move one character or line; C-h is no longer help."
  (should (eq (config-test/global-key "C-h") #'backward-char))
  (should (eq (config-test/global-key "C-l") #'forward-char))
  (should (eq (config-test/global-key "C-j") #'next-line))
  (should (eq (config-test/global-key "C-k") #'previous-line)))

(ert-deftest config-test/word-paragraph-and-buffer-motion-keys ()
  "M-h and M-l move by word, M-j and M-k by paragraph, M-< and M-> to the buffer ends."
  (should (eq (config-test/global-key "M-h") #'backward-word))
  (should (eq (config-test/global-key "M-l") #'forward-word))
  (should (eq (config-test/global-key "M-j") #'forward-paragraph))
  (should (eq (config-test/global-key "M-k") #'backward-paragraph))
  (should (eq (config-test/global-key "M-<") #'beginning-of-buffer))
  (should (eq (config-test/global-key "M->") #'end-of-buffer)))

(ert-deftest config-test/line-start-and-end-keys ()
  "C-a and C-e go to the start and end of the line (keys.json)."
  (should (eq (config-test/global-key "C-a") #'move-beginning-of-line))
  (should (eq (config-test/global-key "C-e") #'move-end-of-line)))

(ert-deftest config-test/line-scroll-keys-are-unset ()
  "C-y is unset in the global map (plan D10); C-e is line end."
  (should-not (config-test/global-key "C-y"))
  (should (eq (config-test/global-key "C-e") #'move-end-of-line)))

(ert-deftest config-test/abort-key-is-ctrl-g ()
  "C-g aborts prompts and selections; it is not a clear key (keys.json)."
  (should (eq (config-test/global-key "C-g") #'keyboard-quit)))

(ert-deftest config-test/shift-motion-keys-select ()
  "Shift on a motion key starts a selection, then moves (keys.json)."
  (let ((transient-mark-mode t))
    (with-temp-buffer
      (insert "abcdef")
      (goto-char (point-min))
      (funcall (key-binding (kbd "C-S-l")))
      (should (region-active-p))
      (should (equal (buffer-substring-no-properties (region-beginning) (region-end)) "a")))))

(ert-deftest config-test/newline-keys ()
  "RET makes a line with indent, C-RET one without, and C-o an electric newline."
  (should (eq (config-test/global-key "RET") #'newline-and-indent))
  (should (eq (config-test/global-key "C-RET") #'newline))
  (should (eq (config-test/global-key "C-o") #'electric-newline-and-maybe-indent)))

(ert-deftest config-test/quit-keys ()
  "C-q kills the buffer, and C-S-q quits Emacs."
  (should (eq (config-test/global-key "C-q") #'kill-current-buffer))
  (should (eq (config-test/global-key "C-S-q") #'save-buffers-kill-terminal)))

(ert-deftest config-test/copy-cut-paste-undo-redo-are-global ()
  "Copy, cut, paste, undo, and redo keep the same keys in every buffer."
  (should (eq (config-test/global-key "C-c") #'kill-ring-save))
  (should (eq (config-test/global-key "C-x") #'kill-region))
  (should (eq (config-test/global-key "C-v") #'yank))
  (should (eq (config-test/global-key "C-z") #'undo-tree-undo))
  (should (eq (config-test/global-key "C-S-z") #'undo-tree-redo)))

(ert-deftest config-test/help-is-on-f1 ()
  "Help moved from C-h to F1, and Helpful's keys live under F1."
  (should (eq (config-test/global-key "<f1> f") #'helpful-callable))
  (should (eq (config-test/global-key "<f1> k") #'helpful-key)))

(ert-deftest config-test/leader-is-a-global-ctrl-space-prefix ()
  "The leader is C-SPC, and its groups keep their commands."
  (should (eq (config-test/global-key "C-SPC") leader/map))
  (should (eq (lookup-key leader/map (kbd "b k")) #'kill-buffer))
  (should (eq (lookup-key leader/map (kbd "f f")) #'find-file)))

(ert-deftest config-test/leader-groups-are-bound ()
  "Every leader binding in leader.el resolves to its command under C-SPC."
  (dolist (binding leader/bindings)
    (should (eq (lookup-key leader/map (kbd (car binding))) (cdr binding)))))

(ert-deftest config-test/multi-cursor-keys-are-under-leader-m ()
  "Multiple cursors run from C-SPC M (multiple-cursors, plan D8)."
  (should (eq (lookup-key leader/map (kbd "M a")) #'mc/mark-all-like-this))
  (should (eq (lookup-key leader/map (kbd "M n")) #'mc/mark-next-like-this)))

(ert-deftest config-test/motion-keys-win-over-mode-maps ()
  "A mode map that binds C-j does not take it from the motion keys (plan D11)."
  (let ((mode-map (make-sparse-keymap)))
    (define-key mode-map (kbd "C-j") #'ignore)
    (with-temp-buffer
      (use-local-map mode-map)
      (should (eq (key-binding (kbd "C-j")) #'next-line)))))

(ert-deftest config-test/corfu-tab-accepts-and-ctrl-keys-keep-corfu-bindings ()
  "TAB inserts the Corfu candidate; C-g quits the popup; C-j is next-line even while a list is live."
  (skip-unless (featurep 'corfu))
  (should (eq (lookup-key corfu-map (kbd "TAB")) #'corfu-insert))
  (should (eq (lookup-key corfu-map (kbd "C-g")) #'corfu-quit))
  (should (eq (config-test/global-key "C-j") #'next-line)))

(ert-deftest config-test/motion-keys-are-off-in-terminal-buffers ()
  "Terminal buffers keep C-j and friends for the shell (Q1)."
  (dolist (hook '(comint-mode-hook term-mode-hook))
    (with-temp-buffer
      (run-hooks hook)
      (should-not keys/motion-active))))

(ert-deftest config-test/evil-is-not-loaded ()
  "Evil and its companion packages are not loaded (their autoloads may still exist)."
  (should-not (featurep 'evil))
  (should-not (featurep 'evil-collection))
  (should-not (featurep 'evil-surround)))

(ert-deftest config-test/dired-h-and-l-and-wdired-keys ()
  "Dired is read-only, so h and l are free; i edits names, and C-SPC C-c and C-SPC C-k commit and abort."
  (require 'wdired)
  (should (eq (lookup-key dired-mode-map (kbd "h")) #'dired-up-directory))
  (should (eq (lookup-key dired-mode-map (kbd "l")) #'dired-find-file))
  (should (eq (lookup-key dired-mode-map (kbd "i")) #'wdired-change-to-wdired-mode))
  (should (eq (lookup-key wdired-mode-map (kbd "C-SPC C-c")) #'wdired-finish-edit))
  (should (eq (lookup-key wdired-mode-map (kbd "C-SPC C-k")) #'wdired-abort-changes)))

(ert-deftest config-test/vterm-sends-motion-keys-to-the-shell ()
  "Inside vterm, C-h and M-h go to the shell, not to the motion commands (plan Q1)."
  (skip-unless (featurep 'vterm))
  (should-not (eq (lookup-key vterm-mode-map (kbd "C-h")) #'backward-char))
  (should-not (eq (lookup-key vterm-mode-map (kbd "M-h")) #'backward-word)))

(ert-deftest config-test/completion-candidate-keys ()
  "TAB accepts a Vertico candidate; C-n and C-p move through them; RET submits."
  (skip-unless (featurep 'vertico))
  (should (eq (lookup-key vertico-map (kbd "TAB")) #'completion/minibuffer-tab))
  (should (eq (command-remapping 'previous-line nil (list vertico-map)) 'vertico-previous))
  (should (eq (lookup-key vertico-map (kbd "RET")) #'vertico-directory-enter)))

(ert-deftest config-test/copy-cut-keys-win-over-minor-mode-prefixes ()
  "Winner, undo-tree, and colorful bind no C-c or C-x prefix that hides copy or cut."
  (with-temp-buffer
    (text-mode)
    (should (eq (key-binding (kbd "C-c")) #'kill-ring-save))
    (should (eq (key-binding (kbd "C-x")) #'kill-region))))

(ert-deftest config-test/copy-cut-keys-in-lisp-buffers ()
  "Lisp buffers copy and cut with C-c and C-x; their C-c commands sit under C-SPC ,."
  (with-temp-buffer
    (emacs-lisp-mode)
    (should (eq (key-binding (kbd "C-c")) #'kill-ring-save))
    (should (eq (key-binding (kbd "C-x")) #'kill-region))
    (should (eq (key-binding (kbd "C-SPC , C-b")) #'elisp-byte-compile-buffer))))

(ert-deftest config-test/paste-replaces-the-selection ()
  "C-v pastes over the active region, as delete-selection-mode does."
  (let ((transient-mark-mode t)
        (kill-ring nil))
    (with-temp-buffer
      (insert "abc")
      (kill-new "X")
      (goto-char (point-min))
      (forward-char 1)
      (push-mark (point) t t)
      (forward-char 1)
      (should (region-active-p))
      ;; The command loop runs pre-command-hook (delete-selection) before the bound command.
      (let ((this-command (key-binding (kbd "C-v"))))
        (run-hooks 'pre-command-hook)
        (command-execute this-command))
      (should (equal (buffer-string) "aXc")))))

(provide 'keys-tests)
;;; keys-tests.el ends here

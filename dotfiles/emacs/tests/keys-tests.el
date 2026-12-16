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
  "Every default key in dotfiles/motion/keys.json runs the command keys.el names.
Motion-map keys are checked in that map, which wins over every mode and global map."
  (dolist (action (keys/read-motion-file))
    (let ((motion (cdr (assq (car action) keys/motion-commands)))
          (global (cdr (assq (car action) keys/global-commands)))
          (keys (cdr (assq 'default (cdr action)))))
      (dolist (key keys)
        (cond (motion (should (equal (list key (lookup-key keys/motion-map (kbd key)))
                                     (list key motion))))
              (global (should (equal (list key (config-test/global-key key))
                                     (list key global)))))))))

(ert-deftest config-test/shared-file-has-only-default-and-completion-states ()
  "The shared key file has one default state and the completion list state."
  (dolist (action (keys/read-motion-file))
    (dolist (state (cdr action))
      (should (memq (car state) '(default completion))))))

(ert-deftest config-test/char-and-line-motion-keys ()
  "M-h, M-j, M-k and M-l move one character or line (decision 0017)."
  (should (eq (config-test/global-key "M-h") #'backward-char))
  (should (eq (config-test/global-key "M-l") #'forward-char))
  (should (eq (config-test/global-key "M-j") #'next-line))
  (should (eq (config-test/global-key "M-k") #'previous-line)))

(ert-deftest config-test/shift-moves-by-the-larger-unit ()
  "Shift on a motion key moves to the line's code edges, by paragraph, or to the text ends; it does not select."
  (should (eq (config-test/global-key "M-H") #'back-to-indentation))
  (should (eq (config-test/global-key "M-L") #'keys/line-code-end))
  (should (eq (config-test/global-key "M-J") #'forward-paragraph))
  (should (eq (config-test/global-key "M-K") #'backward-paragraph))
  (should (eq (config-test/global-key "M-i") #'scroll-down-command))
  (should (eq (config-test/global-key "M-u") #'scroll-up-command))
  (should (eq (config-test/global-key "M-I") #'beginning-of-buffer))
  (should (eq (config-test/global-key "M-U") #'end-of-buffer))
  (let ((transient-mark-mode t))
    (with-temp-buffer
      (insert "abc def")
      (goto-char (point-min))
      (funcall (key-binding (kbd "M-L")))
      (should-not (region-active-p)))))

(ert-deftest config-test/word-motion-keys ()
  "M-y and M-o move by word (decision 0031)."
  (should (eq (config-test/global-key "M-y") #'backward-word))
  (should (eq (config-test/global-key "M-o") #'forward-word)))

(ert-deftest config-test/line-start-and-end-keys ()
  "M-H and M-L reach the indent and the code end; M-Y and M-O the true line ends (decisions 0019, 0031)."
  (should (eq (config-test/global-key "M-H") #'back-to-indentation))
  (should (eq (config-test/global-key "M-L") #'keys/line-code-end))
  (should (eq (config-test/global-key "M-Y") #'move-beginning-of-line))
  (should (eq (config-test/global-key "M-O") #'move-end-of-line))
  (with-temp-buffer
    (emacs-lisp-mode)
    (insert "  (foo bar)   ; note  ")
    (keys/line-code-end)
    (should (equal (buffer-substring (line-beginning-position) (point)) "  (foo bar)"))))

(ert-deftest config-test/bracket-keys ()
  "M-p goes to the matching bracket, or out to the enclosing one (decision 0019)."
  (should (eq (config-test/global-key "M-9") #'backward-list))
  (should (eq (config-test/global-key "M-0") #'forward-list))
  (should (eq (config-test/global-key "M-(") #'backward-up-list))
  (should (eq (config-test/global-key "M-)") #'down-list))
  (with-temp-buffer
    (emacs-lisp-mode)
    (insert "(a (b c) d)")
    (goto-char 4)
    (keys/bracket-match)
    (should (= (point) 8))
    (keys/bracket-match)
    (should (= (point) 4))
    (goto-char 6)
    (keys/bracket-match)
    (should (= (point) 4))))

(ert-deftest config-test/line-scroll-keys-are-unset ()
  "C-y is unset in the global map (plan D10)."
  (should-not (config-test/global-key "C-y")))

(ert-deftest config-test/abort-key-is-ctrl-g ()
  "C-g aborts prompts and selections; it is not a clear key (keys.json)."
  (should (eq (config-test/global-key "C-g") #'keyboard-quit)))

(ert-deftest config-test/selection-toggle-extends-with-every-motion ()
  "M-SPC starts a selection that plain motions extend; M-SPC again ends it (decision 0020)."
  (let ((transient-mark-mode t))
    (with-temp-buffer
      (insert "abc def")
      (goto-char (point-min))
      (funcall (key-binding (kbd "M-SPC")))
      (funcall (key-binding (kbd "M-o")))
      (should (region-active-p))
      (should (equal (buffer-substring-no-properties (region-beginning) (region-end)) "abc"))
      (funcall (key-binding (kbd "M-SPC")))
      (should-not (region-active-p)))))

(ert-deftest config-test/select-line-and-all ()
  "M-6 selects the line, and C-a the whole buffer."
  (should (eq (config-test/global-key "C-a") #'mark-whole-buffer))
  (should (eq (config-test/global-key "M-7") #'mark-paragraph))
  (let ((transient-mark-mode t))
    (with-temp-buffer
      (insert "one\ntwo\n")
      (goto-char 6)
      (keys/select-line)
      (should (equal (buffer-substring-no-properties (region-beginning) (region-end)) "two")))))

(ert-deftest config-test/deletion-keys-keep-the-kill-ring ()
  "The deletion keys delete without touching the kill ring (decisions 0021, 0031)."
  (should (eq (config-test/global-key "M-d") #'delete-backward-char))
  (should (eq (config-test/global-key "M-f") #'delete-forward-char))
  (should (eq (config-test/global-key "M-e") #'keys/delete-word-backward))
  (should (eq (config-test/global-key "M-r") #'keys/delete-word-forward))
  (should (eq (config-test/global-key "M-D") #'keys/delete-to-line-start))
  (should (eq (config-test/global-key "M-F") #'keys/delete-to-line-end))
  (should (eq (config-test/global-key "M-g") #'keys/delete-line))
  (let ((kill-ring nil))
    (with-temp-buffer
      (insert "alpha beta gamma\nnext")
      (goto-char 12)
      (keys/delete-word-backward 1)
      (should (equal (buffer-substring (line-beginning-position) (line-end-position)) "alpha gamma"))
      (keys/delete-to-line-end)
      (should (equal (buffer-substring (line-beginning-position) (line-end-position)) "alpha "))
      (keys/delete-line)
      (should (equal (buffer-string) "next"))
      (should-not kill-ring))))

(ert-deftest config-test/line-deletion-stops-at-the-code-edges ()
  "M-D and M-F delete over the span M-H and M-L move; at the edge, to the true line end (decision 0031)."
  (with-temp-buffer
    (emacs-lisp-mode)
    (insert "  (foo bar)   ; note")
    (goto-char 8)
    (keys/delete-to-line-end)
    (should (equal (buffer-string) "  (foo    ; note"))
    (goto-char 7)
    (keys/delete-to-line-end)
    (should (equal (buffer-string) "  (foo"))
    (keys/delete-to-line-start)
    (should (equal (buffer-string) "  "))
    (keys/delete-to-line-start)
    (should (equal (buffer-string) ""))))

(ert-deftest config-test/copy-without-selection-copies-the-line ()
  "C-c with no selection copies the current line (decision 0022)."
  (let ((kill-ring nil)
        (interprogram-cut-function nil)
        (transient-mark-mode t))
    (with-temp-buffer
      (insert "first\nsecond\n")
      (goto-char 8)
      (keys/copy)
      (should (equal (car kill-ring) "second\n")))))

(ert-deftest config-test/search-keys ()
  "C-f searches; C-n and C-p step through the matches; C-r replaces (decision 0023)."
  (should (eq (config-test/global-key "C-f") #'isearch-forward))
  (should (eq (config-test/global-key "C-n") #'keys/search-next))
  (should (eq (config-test/global-key "C-p") #'keys/search-previous))
  (should (eq (config-test/global-key "C-r") #'keys/replace))
  (should (eq (lookup-key isearch-mode-map (kbd "C-n")) #'isearch-repeat-forward))
  (should (eq (lookup-key isearch-mode-map (kbd "TAB")) #'isearch-toggle-regexp))
  (let ((keys/last-search 'isearch)
        (keys/last-search-string "foo")
        (keys/last-search-regexp nil))
    (with-temp-buffer
      (insert "foo bar foo baz")
      (goto-char (point-min))
      (keys/search-next)
      (should (= (point) 9))
      (keys/search-next)
      (should (= (point) 1))
      (keys/search-previous)
      (should (= (point) 9)))))

(ert-deftest config-test/file-pane-and-command-keys ()
  "The file keys, panes, and command entries (decisions 0025, 0026, 0032)."
  (should (eq (config-test/global-key "C-h") #'keys/file-parent))
  (should (eq (config-test/global-key "C-k") #'keys/file-previous))
  (should (eq (config-test/global-key "C-l") #'keys/file-open))
  (should (eq (config-test/global-key "C-j") #'keys/file-next))
  (should (eq (config-test/global-key "C-M-h") #'keys/pane-left))
  (should (eq (config-test/global-key "C-M-j") #'keys/pane-down))
  (should (eq (config-test/global-key "C-M-k") #'keys/pane-up))
  (should (eq (config-test/global-key "C-M-l") #'keys/pane-right))
  (should (eq (config-test/global-key "M-s") #'other-window))
  (should (eq (config-test/global-key "M-3") #'delete-other-windows))
  (should (eq (config-test/global-key "M-;") #'recenter-top-bottom))
  (should (eq (config-test/global-key "M-a") #'execute-extended-command))
  (should (eq (config-test/global-key "M-.") #'xref-find-definitions))
  (should (eq (config-test/global-key "M-?") #'xref-find-references))
  (should (eq (config-test/global-key "M-[") #'xref-go-back))
  (should (eq (config-test/global-key "M-]") #'xref-go-forward)))

(ert-deftest config-test/directory-keys-move-by-character ()
  "In a directory, M-h and M-l move by character like everywhere else (decision 0032)."
  (with-temp-buffer
    (dired-mode default-directory)
    (should (eq (key-binding (kbd "M-h")) #'backward-char))
    (should (eq (key-binding (kbd "M-l")) #'forward-char))))

(defmacro config-test/with-file-tree (&rest body)
  "Run BODY in a temporary directory holding .env, b.txt, a.txt and sub/."
  (declare (indent 0))
  `(let* ((root (file-name-as-directory (make-temp-file "keys-files" t)))
          (opened nil))
     (unwind-protect
         (progn
           (dolist (name '(".env" "b.txt" "a.txt"))
             (with-temp-file (expand-file-name name root) (insert name)))
           (make-directory (expand-file-name "sub" root))
           ,@body)
       (dolist (buffer (buffer-list))
         (when (string-prefix-p root (or (buffer-local-value 'default-directory buffer) ""))
           (kill-buffer buffer)))
       (delete-directory root t))))

(ert-deftest config-test/file-keys-walk-the-directory ()
  "C-j and C-k open the next and previous file, hidden files included, directories skipped,
wrapping at the ends; C-h shows the directory with point on the file (decision 0032)."
  (config-test/with-file-tree
    (should (equal (sort (keys/directory-file-names root) #'string<) '(".env" "a.txt" "b.txt")))
    (should-not (member "sub" (keys/directory-file-names root)))
    ;; The order is the directory view's, here with a hidden file first.
    (let ((dired-listing-switches "-lA --sort=version"))
      (should (equal (keys/directory-file-names root) '(".env" "a.txt" "b.txt"))))
    (should-not (dired-find-buffer-nocreate root))
    (let* ((names (keys/directory-file-names root))
           (last (car (last names))))
      (find-file (expand-file-name last root))
      (keys/file-next)
      (should (equal (file-name-nondirectory buffer-file-name) (car names)))
      (keys/file-previous)
      (should (equal (file-name-nondirectory buffer-file-name) last))
      (should (get-file-buffer (expand-file-name (car names) root)))
      (keys/file-open)
      (should (equal (file-name-nondirectory buffer-file-name) last))
      (keys/file-parent)
      (should (derived-mode-p 'dired-mode))
      (should (equal (dired-get-filename 'no-dir t) last)))))

(ert-deftest config-test/pane-keys-move-by-direction ()
  "C-M-h and C-M-l select the pane to the left and right; vterm keeps them (decision 0032)."
  (save-window-excursion
    (delete-other-windows)
    (let* ((left (selected-window))
           (right (split-window-right)))
      (keys/pane-right)
      (should (eq (selected-window) right))
      (should-error (keys/pane-right) :type 'user-error)
      (should (eq (selected-window) right))
      (keys/pane-left)
      (should (eq (selected-window) left))
      ;; A directory window marked no-other-window, like Dirvish's side bar, is reached;
      ;; another no-other-window pane is passed over.
      (let ((directory (dired-noselect temporary-file-directory))
            (other (get-buffer-create " *keys-pane-test*")))
        (unwind-protect
            (progn
              (set-window-buffer right directory)
              (set-window-parameter right 'no-other-window t)
              (keys/pane-right)
              (should (eq (selected-window) right))
              (keys/pane-left)
              (set-window-buffer right other)
              (should-error (keys/pane-right) :type 'user-error)
              (should (eq (selected-window) left)))
          (set-window-parameter right 'no-other-window nil)
          (kill-buffer directory)
          (kill-buffer other)))))
  (when (require 'vterm nil t)
    (should (eq (lookup-key vterm-mode-map (kbd "C-M-h")) #'keys/pane-left))
    (should (eq (lookup-key vterm-mode-map (kbd "C-M-l")) #'keys/pane-right))))

(ert-deftest config-test/newline-keys ()
  "RET makes a line with indent, C-RET one without, and C-o an electric newline."
  (should (eq (config-test/global-key "RET") #'newline-and-indent))
  (should (eq (config-test/global-key "C-RET") #'newline))
  (should (eq (config-test/global-key "C-o") #'electric-newline-and-maybe-indent)))

(ert-deftest config-test/close-and-reopen-keys ()
  "C-q kills the buffer, and C-S-q reopens the last killed file (decision 0027)."
  (should (eq (config-test/global-key "C-q") #'kill-current-buffer))
  (should (eq (config-test/global-key "C-S-q") #'keys/reopen)))

(ert-deftest config-test/reopen-restores-the-last-killed-file ()
  "C-S-q visits the file of the buffer C-q killed, at the same place."
  (let ((file (make-temp-file "keys-reopen-" nil ".txt" "line one\nline two\n"))
        (keys/closed-files nil))
    (unwind-protect
        (progn
          (with-current-buffer (find-file-noselect file)
            (goto-char 10)
            (kill-buffer))
          (keys/reopen)
          (should (equal buffer-file-name file))
          (should (= (point) 10))
          (kill-buffer))
      (delete-file file))))

(ert-deftest config-test/copy-cut-paste-undo-redo-are-global ()
  "Copy, cut, paste, undo, and redo keep the same keys in every buffer."
  (should (eq (config-test/global-key "C-c") #'keys/copy))
  (should (eq (config-test/global-key "C-x") #'keys/cut))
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
  "A mode map that binds M-j does not take it from the motion keys."
  (let ((mode-map (make-sparse-keymap)))
    (define-key mode-map (kbd "M-j") #'ignore)
    (with-temp-buffer
      (use-local-map mode-map)
      (should (eq (key-binding (kbd "M-j")) #'next-line)))))

(ert-deftest config-test/corfu-tab-accepts-and-ctrl-keys-keep-corfu-bindings ()
  "TAB inserts the Corfu candidate; C-g quits the popup; C-n and C-p move through it."
  (skip-unless (featurep 'corfu))
  (should (eq (lookup-key corfu-map (kbd "TAB")) #'corfu-insert))
  (should (eq (lookup-key corfu-map (kbd "C-g")) #'corfu-quit))
  (should (eq (lookup-key corfu-map (kbd "C-n")) #'corfu-next))
  (should (eq (lookup-key corfu-map (kbd "C-p")) #'corfu-previous)))

(ert-deftest config-test/motion-keys-are-off-in-terminal-buffers ()
  "Terminal buffers keep M-j and friends for the shell (Q1)."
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
  "Inside vterm, M-h and M-l go to the shell, not to the motion commands (plan Q1)."
  (skip-unless (featurep 'vterm))
  (should-not (eq (lookup-key vterm-mode-map (kbd "M-h")) #'backward-char))
  (should-not (eq (lookup-key vterm-mode-map (kbd "M-l")) #'forward-char)))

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
    (should (eq (key-binding (kbd "C-c")) #'keys/copy))
    (should (eq (key-binding (kbd "C-x")) #'keys/cut))))

(ert-deftest config-test/cut-wins-over-major-mode-prefixes ()
  "C-x is cut even in modes whose maps bind a C-x prefix."
  (should (eq (lookup-key keys/motion-map (kbd "C-x")) #'keys/cut))
  (require 'org)
  (with-temp-buffer
    (org-mode)
    (should (eq (key-binding (kbd "C-x")) #'keys/cut)))
  (require 'markdown-mode)
  (with-temp-buffer
    (markdown-mode)
    (should (eq (key-binding (kbd "C-x")) #'keys/cut))))

(ert-deftest config-test/duplicate-emacs-keys-are-unset ()
  "Emacs defaults that duplicate keys.json actions are unset."
  (dolist (key '("C-b" "C-d" "C-e" "C-s" "C-w" "M-w" "M-v" "M-<" "M->"
                 "M-m" "M-%" "M-!" "M-x" "M-X" "M-," "C-M-n" "C-M-p"
                 "C-M-u" "C-M-%"))
    (should-not (config-test/global-key key))))

(ert-deftest config-test/copy-cut-keys-in-lisp-buffers ()
  "Lisp buffers copy and cut with C-c and C-x; their C-c commands sit under C-SPC ,."
  (with-temp-buffer
    (emacs-lisp-mode)
    (should (eq (key-binding (kbd "C-c")) #'keys/copy))
    (should (eq (key-binding (kbd "C-x")) #'keys/cut))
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

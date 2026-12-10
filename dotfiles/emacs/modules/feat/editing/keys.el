;;; keys.el --- Global keys of the motion-key standard -*- lexical-binding: t; -*-

;; gud binds C-x C-a while loading, which fails once C-x is the cut command.
;; Load it while C-x is still a prefix; its C-x keys are retired with the prefix.
(require 'gud)
(require 'json)
(require 'seq)
(require 'subr-x)

;; The keys come from dotfiles/motion/keys.json, state default.  The standard
;; itself is ryzome's docs/keymap/standard.md; docs/motion-keys.md says how each
;; program reads it.  nushell and pi read the same file.
(defconst keys/motion-file
  (expand-file-name "../../../../motion/keys.json"
                    (file-name-directory
                     (file-truename (or load-file-name buffer-file-name
                                        default-directory))))
  "The shared key file, dotfiles/motion/keys.json.")

;;;; Commands the standard needs and Emacs lacks

(defun keys/line-code-end ()
  "Move to the end of the code on this line, before a trailing comment and blanks."
  (interactive "^")
  (let ((bol (line-beginning-position)))
    (end-of-line)
    (let ((ppss (syntax-ppss)))
      (when (nth 4 ppss)
        (goto-char (max bol (nth 8 ppss)))))
    (skip-chars-backward " \t" bol)))

(defun keys/bracket-match ()
  "Jump to the matching bracket when on one, else to the enclosing open bracket."
  (interactive "^")
  (let ((syntax (and (char-after) (char-syntax (char-after)))))
    (cond ((eq syntax ?\() (forward-list) (backward-char))
          ((eq syntax ?\)) (forward-char) (backward-list))
          (t (backward-up-list 1 t t)))))

(defun keys/toggle-selection ()
  "Start a selection at point, or end the active one.
While it is active, every motion extends it (transient mark)."
  (interactive)
  (if (region-active-p)
      (deactivate-mark)
    (push-mark nil t t)))

(defun keys/escape ()
  "End the selection; with none, quit as \\[keyboard-quit] does."
  (interactive)
  (if (region-active-p)
      (deactivate-mark)
    (keyboard-quit)))

(defun keys/select-line ()
  "Select the current line.  Again on a selected line, extend to the next line."
  (interactive)
  (if (and (region-active-p) (eolp))
      (progn (forward-line 1) (end-of-line))
    (goto-char (line-beginning-position))
    (push-mark nil t t)
    (end-of-line)))

(defun keys/select-grow ()
  "Select the symbol at point; with a selection, grow it to the enclosing group."
  (interactive)
  (if (fboundp 'er/expand-region)
      (funcall 'er/expand-region 1)
    (if (not (region-active-p))
        (let ((bounds (or (bounds-of-thing-at-point 'symbol)
                          (bounds-of-thing-at-point 'sexp))))
          (if (not bounds)
              (user-error "Nothing to select here")
            (push-mark (car bounds) t t)
            (goto-char (cdr bounds))))
      (goto-char (region-beginning))
      (backward-up-list 1 t t)
      (push-mark (save-excursion (forward-sexp) (point)) t t))))

(defun keys/select-inside ()
  "Select the text inside the enclosing quotes or brackets."
  (interactive)
  (let* ((ppss (syntax-ppss))
         (start (if (nth 3 ppss) (nth 8 ppss) (nth 1 ppss))))
    (unless start (user-error "Not inside quotes or brackets"))
    (goto-char start)
    (let ((inner (1+ start)))
      (forward-sexp)
      (backward-char)
      (push-mark inner t t))))

(defun keys/delete-motion (motion)
  "Delete the text MOTION moves over, without saving it in the kill ring."
  (let ((start (point)))
    (funcall motion)
    (delete-region start (point))))

(defun keys/delete-word-backward (&optional n)
  "Delete N words before point; deleted text does not reach the clipboard."
  (interactive "p")
  (keys/delete-motion (lambda () (backward-word n))))

(defun keys/delete-word-forward (&optional n)
  "Delete N words after point; deleted text does not reach the clipboard."
  (interactive "p")
  (keys/delete-motion (lambda () (forward-word n))))

(defun keys/delete-to-line-start ()
  "Delete from the first non-blank character to point.
At or before the first non-blank, delete from the start of the line instead.
This is the span `back-to-indentation' moves over (decision 0031)."
  (interactive)
  (let ((indent (save-excursion (back-to-indentation) (point))))
    (delete-region (if (> (point) indent) indent (line-beginning-position)) (point))))

(defun keys/delete-to-line-end ()
  "Delete from point to the end of the code on this line.
At or after the end of the code, delete to the end of the line instead.
This is the span `keys/line-code-end' moves over (decision 0031)."
  (interactive)
  (let ((code-end (save-excursion (keys/line-code-end) (point))))
    (delete-region (point) (if (< (point) code-end) code-end (line-end-position)))))

(defun keys/delete-line ()
  "Delete the current line and its newline."
  (interactive)
  (delete-region (line-beginning-position)
                 (min (point-max) (1+ (line-end-position)))))

(defun keys/line-bounds ()
  "The current line with its newline, as (START . END)."
  (cons (line-beginning-position) (min (point-max) (1+ (line-end-position)))))

(defun keys/copy ()
  "Copy the selection; with none, copy the current line."
  (interactive)
  (if (use-region-p)
      (call-interactively #'kill-ring-save)
    (let ((line (keys/line-bounds)))
      (kill-ring-save (car line) (cdr line)))))

(defun keys/cut ()
  "Cut the selection; with none, cut the current line."
  (interactive)
  (if (use-region-p)
      (call-interactively #'kill-region)
    (let ((line (keys/line-bounds)))
      (kill-region (car line) (cdr line)))))

;;;; Search: C-f searches, C-n and C-p step through the last search's matches

(defvar keys/last-search 'isearch
  "What C-n and C-p step through: `isearch' or `next-error' (xref, grep).")
(defvar keys/last-search-string nil "The query of the last isearch.")
(defvar keys/last-search-regexp nil "Non-nil when the last isearch was a regexp search.")

(defun keys/remember-isearch ()
  "Record the finished isearch for C-n and C-p."
  (unless (string-empty-p isearch-string)
    (setq keys/last-search 'isearch
          keys/last-search-string isearch-string
          keys/last-search-regexp isearch-regexp)))
(add-hook 'isearch-mode-end-hook #'keys/remember-isearch)

(defun keys/remember-next-error (&rest _)
  "Record that C-n and C-p step through a list of locations."
  (setq keys/last-search 'next-error))
(dolist (command '(xref-find-definitions xref-find-references grep rgrep consult-ripgrep))
  (advice-add command :after #'keys/remember-next-error))

(defun keys/search-step (forward)
  "Go to the next match of the last search; FORWARD nil goes back.  Wraps around."
  (if (eq keys/last-search 'next-error)
      (if forward (next-error) (previous-error))
    (unless keys/last-search-string (user-error "No search yet"))
    (let ((search (if keys/last-search-regexp
                      (if forward #'re-search-forward #'re-search-backward)
                    (if forward #'search-forward #'search-backward)))
          (case-fold-search (isearch-no-upper-case-p keys/last-search-string
                                                     keys/last-search-regexp))
          (from (point)))
      (when forward (forward-char 1))
      (if (funcall search keys/last-search-string nil t)
          (when forward (goto-char (match-beginning 0)))
        (goto-char (if forward (point-min) (point-max)))
        (if (funcall search keys/last-search-string nil t)
            (progn (when forward (goto-char (match-beginning 0)))
                   (message "Wrapped"))
          (goto-char from)
          (user-error "No match for %s" keys/last-search-string))))))

(defun keys/search-next ()
  "Go to the next match of the last search or location list."
  (interactive)
  (keys/search-step t))

(defun keys/search-previous ()
  "Go to the previous match of the last search or location list."
  (interactive)
  (keys/search-step nil))

(defvar keys/replace-regexp nil "Non-nil while the replace prompt is in regexp form.")

(defun keys/replace-toggle-regexp ()
  "Switch the replace prompt between plain text and regexp."
  (interactive)
  (setq keys/replace-regexp (not keys/replace-regexp))
  (message (if keys/replace-regexp "Replace: regexp" "Replace: plain text")))

(defvar keys/replace-minibuffer-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map minibuffer-local-map)
    (define-key map (kbd "TAB") #'keys/replace-toggle-regexp)
    map)
  "The replace prompt's keys: TAB switches between plain text and regexp.")

(defun keys/replace ()
  "Query-replace; TAB in the first prompt switches to regexp replacement."
  (interactive)
  (barf-if-buffer-read-only)
  (let* ((keys/replace-regexp nil)
         (from (read-from-minibuffer "Replace (TAB: regexp): " nil
                                     keys/replace-minibuffer-map nil
                                     'query-replace-history))
         (regexp keys/replace-regexp)
         (to (read-from-minibuffer (format "Replace %s%s with: "
                                           (if regexp "regexp " "") from)
                                   nil nil nil 'query-replace-history)))
    (if regexp
        (query-replace-regexp from to)
      (query-replace from to))))

(defun keys/history-search ()
  "Search the command history."
  (interactive)
  (call-interactively (if (fboundp 'consult-complex-command)
                          'consult-complex-command
                        #'repeat-complex-command)))

(with-eval-after-load 'isearch
  (define-key isearch-mode-map (kbd "C-n") #'isearch-repeat-forward)
  (define-key isearch-mode-map (kbd "C-p") #'isearch-repeat-backward)
  (define-key isearch-mode-map (kbd "C-f") #'isearch-repeat-forward)
  (define-key isearch-mode-map (kbd "TAB") #'isearch-toggle-regexp)
  (define-key isearch-mode-map (kbd "<tab>") #'isearch-toggle-regexp)
  (define-key isearch-mode-map (kbd "C-r") #'isearch-query-replace))

;;;; Region focus: C-h navigation, C-k location or command, C-l content, C-j input

(defun keys/terminal-buffer-p (buffer)
  "Non-nil when BUFFER is a terminal."
  (with-current-buffer buffer
    (derived-mode-p 'vterm-mode 'term-mode 'eat-mode 'comint-mode)))

(defun keys/side-dired-window ()
  "A side window that shows a directory, or nil."
  (seq-find (lambda (w)
              (and (window-parameter w 'window-side)
                   (with-current-buffer (window-buffer w)
                     (derived-mode-p 'dired-mode))))
            (window-list)))

(defun keys/region-navigation ()
  "Go to the Dirvish side window, opening it when absent."
  (interactive)
  (let ((window (keys/side-dired-window)))
    (cond (window (select-window window))
          ((fboundp 'dirvish-side) (call-interactively 'dirvish-side))
          (t (dired-jump)))))

(defun keys/region-location ()
  "Go to the active minibuffer, if there is one."
  (interactive)
  (if-let ((window (active-minibuffer-window)))
      (select-window window)
    (message "No active minibuffer")))

(defun keys/ordinary-window-p (window)
  "Non-nil when WINDOW is an editing window: not a side, minibuffer, or terminal."
  (and (not (window-minibuffer-p window))
       (not (window-parameter window 'window-side))
       (not (keys/terminal-buffer-p (window-buffer window)))))

(defun keys/region-content ()
  "Go to the most recently used editing window."
  (interactive)
  (unless (keys/ordinary-window-p (selected-window))
    (let ((window (car (sort (seq-filter #'keys/ordinary-window-p (window-list))
                             (lambda (a b) (> (window-use-time a) (window-use-time b)))))))
      (if window
          (select-window window)
        (message "No editing window")))))

(defun keys/region-input ()
  "Go to a vterm window, opening one when absent."
  (interactive)
  (let ((window (seq-find (lambda (w)
                            (with-current-buffer (window-buffer w)
                              (derived-mode-p 'vterm-mode)))
                          (window-list))))
    (cond (window (select-window window))
          ((fboundp 'vterm-other-window) (call-interactively 'vterm-other-window))
          (t (user-error "vterm is not available")))))

;;;; Buffers as tabs, frames as windows, closing and reopening

(defun keys/new-buffer ()
  "Open a new empty buffer."
  (interactive)
  (let ((buffer (generate-new-buffer "untitled")))
    (switch-to-buffer buffer)
    (funcall (default-value 'major-mode))))

(defun keys/select-tab (n)
  "Return a command that selects tab-bar tab N; 9 selects the last tab."
  (lambda ()
    (interactive)
    (tab-bar-select-tab (if (= n 9) (length (funcall tab-bar-tabs-function)) n))))

(defun keys/other-window-previous ()
  "Select the previous window."
  (interactive)
  (other-window -1))

(defvar keys/closed-files nil
  "Files of killed buffers, most recent first, as (FILE . POINT).")

(defun keys/remember-closed-file ()
  "Record the file of a buffer being killed, for \\[keys/reopen]."
  (when buffer-file-name
    (push (cons buffer-file-name (point)) keys/closed-files)))
(add-hook 'kill-buffer-hook #'keys/remember-closed-file)

(defun keys/reopen ()
  "Reopen the file of the most recently killed buffer."
  (interactive)
  (let ((entry (pop keys/closed-files)))
    (unless entry (user-error "No closed file to reopen"))
    (find-file (car entry))
    (goto-char (cdr entry))))

;;;; The table: action names in keys.json to Emacs commands

(defconst keys/motion-commands
  `((char-left . backward-char)
    (char-right . forward-char)
    (line-down . next-line)
    (line-up . previous-line)
    (word-backward . backward-word)
    (word-forward . forward-word)
    (paragraph-backward . backward-paragraph)
    (paragraph-forward . forward-paragraph)
    (page-up . scroll-down-command)
    (page-down . scroll-up-command)
    (buffer-start . beginning-of-buffer)
    (buffer-end . end-of-buffer)
    (line-indent-start . back-to-indentation)
    (line-code-end . keys/line-code-end)
    (line-start . move-beginning-of-line)
    (line-end . move-end-of-line)
    (bracket-group-backward . backward-list)
    (bracket-group-forward . forward-list)
    (bracket-out . backward-up-list)
    (bracket-in . down-list)
    (bracket-match . keys/bracket-match)
    (select-toggle . keys/toggle-selection)
    (select-line . keys/select-line)
    (select-paragraph . mark-paragraph)
    (select-grow . keys/select-grow)
    (select-inside . keys/select-inside)
    (select-all . mark-whole-buffer)
    (delete-char-backward . delete-backward-char)
    (delete-char-forward . delete-forward-char)
    (delete-word-backward . keys/delete-word-backward)
    (delete-word-forward . keys/delete-word-forward)
    (delete-to-line-start . keys/delete-to-line-start)
    (delete-to-line-end . keys/delete-to-line-end)
    (delete-line . keys/delete-line)
    (search . isearch-forward)
    (replace . keys/replace)
    (history-search . keys/history-search)
    (region-navigation . keys/region-navigation)
    (region-location . keys/region-location)
    (region-content . keys/region-content)
    (region-input . keys/region-input)
    (tab-new . keys/new-buffer)
    (tab-next . next-buffer)
    (tab-previous . previous-buffer)
    (window-new . make-frame-command)
    (window-close . delete-frame)
    ,@(mapcar (lambda (n) (cons (intern (format "tab-select-%d" n)) (keys/select-tab n)))
              (number-sequence 1 9))
    (location-back . xref-go-back)
    (location-forward . xref-go-forward)
    (pane-next . other-window)
    (pane-previous . keys/other-window-previous)
    (pane-close . delete-window)
    (pane-only . delete-other-windows)
    (split-below . split-window-below)
    (split-right . split-window-right)
    (recenter . recenter-top-bottom)
    (palette . execute-extended-command)
    (shell-command . shell-command)
    (buffer-switch . ,(if (fboundp 'consult-buffer) 'consult-buffer 'switch-to-buffer))
    (find-definitions . xref-find-definitions)
    (find-references . xref-find-references)
    (quit . kill-current-buffer)
    (reopen . keys/reopen))
  "The Emacs command for each action in keys.json that Emacs binds in its motion map.")

(defconst keys/global-commands
  '((cut . keys/cut)
    (copy . keys/copy)
    (paste . yank)
    (undo . undo-tree-undo)
    (redo . undo-tree-redo)
    (search-next . keys/search-next)
    (search-previous . keys/search-previous)
    (clear . keyboard-quit))
  "Actions bound only in the global map, so the minibuffer, Corfu, and Isearch
keep their own keys on these chords.")

(defun keys/read-motion-file ()
  "Return the actions in `keys/motion-file'.
Each entry is (ACTION . ((STATE . KEYS) ...)), with symbols for names and lists of
key strings for KEYS."
  (with-temp-buffer
    (insert-file-contents keys/motion-file)
    (cdr (assq 'actions (json-parse-buffer :object-type 'alist :array-type 'list)))))

;; The keys win over every mode's own key on the same chord.  A mode map is
;; searched before the global map, so they live in an emulation keymap, which is
;; searched before any mode map.  It is off in terminal buffers, which keep their
;; keys for the shell, and in the minibuffer, where its completion maps keep
;; their keys; the global bindings still apply there.
(defvar keys/motion-map (make-sparse-keymap)
  "The shared keys, searched before any mode's keymap.")

(defvar-local keys/motion-active t
  "Non-nil when `keys/motion-map' applies in this buffer.")

;; In a directory, left and right go out and in, and the location keys walk the
;; directory history (decision 0025).  This map comes before the motion map.
(defvar keys/directory-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "M-h") #'dired-up-directory)
    (define-key map (kbd "M-l") #'dired-find-file)
    map)
  "Keys that differ in directory buffers.")

(defvar-local keys/directory-active nil
  "Non-nil in directory buffers, where `keys/directory-map' applies.")

(with-eval-after-load 'dirvish
  (when (fboundp 'dirvish-history-go-backward)
    (define-key keys/directory-map (kbd "M-[") 'dirvish-history-go-backward)
    (define-key keys/directory-map (kbd "M-]") 'dirvish-history-go-forward)))

(add-hook 'dired-mode-hook (lambda () (setq-local keys/directory-active t)))

(add-to-list 'emulation-mode-map-alists
             `((keys/motion-active . ,keys/motion-map)))
(add-to-list 'emulation-mode-map-alists
             `((keys/directory-active . ,keys/directory-map)))

(defun keys/apply-motion-keys ()
  "Bind each action's default keys to its Emacs command."
  (dolist (action (keys/read-motion-file))
    (let ((motion (cdr (assq (car action) keys/motion-commands)))
          (global (cdr (assq (car action) keys/global-commands)))
          (keys (cdr (assq 'default (cdr action)))))
      (dolist (key keys)
        (cond (motion
               (global-set-key (kbd key) motion)
               (define-key keys/motion-map (kbd key) motion))
              (global
               (global-set-key (kbd key) global)))))))

(keys/apply-motion-keys)

;; X and pgtk report Ctrl+Shift+Tab as C-S-<iso-lefttab>.
(global-set-key (kbd "C-S-<iso-lefttab>") #'previous-buffer)
(define-key keys/motion-map (kbd "C-S-<iso-lefttab>") #'previous-buffer)
;; Escape ends a selection (decision 0020); without one it quits.
(define-key keys/motion-map (kbd "<escape>") #'keys/escape)

(dolist (hook '(term-mode-hook comint-mode-hook vterm-mode-hook eat-mode-hook
                minibuffer-setup-hook))
  (add-hook hook (lambda () (setq-local keys/motion-active nil))))

;; Candidate lists keep C-n and C-p now that they are not next-line and
;; previous-line (keys.json, state completion).
(with-eval-after-load 'corfu
  (define-key corfu-map (kbd "C-n") 'corfu-next)
  (define-key corfu-map (kbd "C-p") 'corfu-previous))
(with-eval-after-load 'vertico
  (define-key vertico-map (kbd "C-n") 'vertico-next)
  (define-key vertico-map (kbd "C-p") 'vertico-previous))

;; Keys outside the standard.  RET makes a line with indent, C-RET one without,
;; and C-o an electric newline.  C-y is unset.  C-g stays keyboard-quit, which
;; aborts prompts.  Help is on F1, since C-h is the navigation region key.
;; M-; is recenter (decision 0025), so comments move to M-' as in ErgoEmacs.
(global-set-key (kbd "RET") #'newline-and-indent)
(global-set-key (kbd "C-RET") #'newline)
(global-set-key (kbd "C-o") #'electric-newline-and-maybe-indent)
(global-set-key (kbd "M-'") #'comment-dwim)
(global-unset-key (kbd "C-y"))

;; Tempel snippet fields work in every mode.
(declare-function snippets/previous-field-or-undefined "snippets" ())
(declare-function snippets/next-field-or-undefined "snippets" ())
(global-set-key (kbd "M-{") #'snippets/previous-field-or-undefined)
(global-set-key (kbd "M-}") #'snippets/next-field-or-undefined)

;; Copy, cut, paste, undo, and redo use the same keys everywhere.  A mode or minor
;; mode map that binds C-c or C-x as a prefix hides these keys in its buffers, so the
;; prefixes are unset here: winner's C-c undo and redo, undo-tree's C-x keys, and
;; colorful's C-x keys.  Winner and undo-tree keep their commands under C-SPC (leader.el).
(keymap-global-unset "C-/")
(keymap-global-unset "C-_")
(with-eval-after-load 'undo-tree
  (keymap-unset undo-tree-map "C-/" t)
  (keymap-unset undo-tree-map "C-_" t)
  (keymap-unset undo-tree-map "C-?" t)
  (keymap-unset undo-tree-map "C-x" t))

(with-eval-after-load 'winner
  (keymap-unset winner-mode-map "C-c" t))

(with-eval-after-load 'colorful-mode
  (keymap-unset colorful-mode-map "C-x" t))

(global-set-key (kbd "C-,") #'funcs/duplicate-line)
(global-set-key (kbd "C-M-z") 'rectangle-mark-mode)


(with-eval-after-load 'compile
  (define-key compilation-mode-map (kbd "r") #'compile)
  (with-eval-after-load 'leader
    (leader/move-c-prefix compilation-mode-map)))

;; Lisp buffers copy with C-c; their C-c commands move under C-SPC , as in org and markdown.
(with-eval-after-load 'leader
  (with-eval-after-load 'elisp-mode
    (dolist (map (list emacs-lisp-mode-map lisp-interaction-mode-map lisp-mode-map))
      (leader/move-c-prefix map))))

;;; keys.el ends here

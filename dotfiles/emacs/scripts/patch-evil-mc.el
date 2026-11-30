;;; patch-evil-mc.el --- Source fixes for evil-mc's compile warnings -*- lexical-binding: t; -*-

;; Run against the installed evil-mc checkout (package.el archive install):
;; emacs --batch -Q -l /path/to/patch-evil-mc.el -f multi-cursor/patch-evil-mc
;; Declarations must be in the source, not the parent Emacs process, because
;; asynchronous native-compilation workers do not load this configuration.
;; Every step is idempotent: text already in place is skipped, and an anchor
;; that matches neither the old nor the new text signals an error.

(defconst multi-cursor/evil-mc-declarations
  '(("evil-mc-command-execute.el"
     (declare-function evil-paredit-yank "ext:evil-paredit")
     (declare-function evil-exchange "ext:evil-exchange")
     (declare-function evil-surround-region "ext:evil-surround")
     (declare-function evil-commentary "ext:evil-commentary")
     (declare-function evil-snipe-repeat "ext:evil-snipe")
     (with-no-warnings (defvar region))
     (defvar undo-stack)
     (defvar undo-stack-pointer)
     (defvar last-position)
     (defvar evil-mc--handler)
     (defvar evil-mc--state-variables)
     (defvar evil-mc--clear-variables)
     (defvar evil-mc-custom-known-commands))
    ("evil-mc-command-record.el"
     (declare-function evil-mc-clear-command "evil-mc-vars" ())
     (declare-function evil-mc-clear-recording-command "evil-mc-vars" ())
     (declare-function evil-mc-clear-command-count "evil-mc-vars" ())
     (declare-function evil-mc-known-command-p "evil-mc-vars" (cmd))
     (declare-function evil-mc-recording-command-p "evil-mc-vars" ())
     (declare-function evil-mc-executing-command-p "evil-mc-vars" ())
     (declare-function evil-mc-recording-debug-p "evil-mc-vars" ())
     (declare-function evil-mc-has-cursors-p "evil-mc-vars" ())
     (defvar evil-mc-command)
     (defvar evil-mc-command-count)
     (defvar evil-mc-recording-command))
    ("evil-mc-common.el"
     (declare-function evil-mc-silence-errors-p "evil-mc-vars" ()))
    ("evil-mc-cursor-make.el"
     (declare-function evil-mc-execute-for-all-cursors "evil-mc-command-execute" (cmd))
     (declare-function evil-visual-rotate "ext:evil")
     (declare-function evil-force-normal-state "ext:evil")
     (declare-function evil-ex-find-next "ext:evil")
     (declare-function evil-inner-symbol "ext:evil")
     (declare-function evil-ex-make-search-pattern "ext:evil")
     (defvar evil-mc-enable-bar-cursor))
    ("evil-mc-region.el"
     (defvar evil-mc-region-overlay-priority))
    ("evil-mc-scratch.el"
     (declare-function evil-mc-execute-for-all-cursors "evil-mc-command-execute" (cmd))
     (defvar buffer-undo-tree)
     (defvar evil-mc-cursor-list))
    ("evil-mc-undo.el"
     (declare-function evil-mc-get-command-undo-list-pointer-pre "evil-mc-command-record" ()))
    ("evil-mc-vars.el"
     (declare-function evil-mc-message "evil-mc-common" (format-string &rest args))
     (defvar evil-mc-custom-known-commands))
    ("evil-mc.el"
     (defvar evil-mc-incompatible-minor-modes)
     (defvar evil-mc-undo-cursors-on-keyboard-quit))))

(defconst multi-cursor/evil-mc-edits
  '(("evil-mc-common.el"
     ("(point-at-bol)" "(pos-bol)" 1)
     ("(point-at-eol)" "(pos-eol)" 1))
    ("evil-mc-region.el"
     ("(point-at-bol)" "(pos-bol)" 1)
     ("(point-at-eol)" "(pos-eol)" 1))
    ("evil-mc-command-execute.el"
     ("(point-at-bol)" "(pos-bol)" 3)
     ("(point-at-eol)" "(pos-eol)" 1)
     ("(defmacro evil-mc-with-region (region form &rest body)\n  \"Execute FORM if there is a REGION. Otherwise execute BODY.\"\n  (declare (indent 2) (debug t))\n  `(if ,region\n       (let ((region-start  (evil-mc-get-region-start ,region))\n             (region-end  (evil-mc-get-region-end ,region))\n             (region-type  (evil-mc-get-region-type ,region)))\n         ,form)\n     ,@body))"
      "(defmacro evil-mc-with-region (reg form &rest body)\n  \"Execute FORM if REG, the current region, is non-nil. Otherwise execute BODY.\"\n  (declare (indent 2) (debug t))\n  `(if ,reg\n       (let ((region-start  (evil-mc-get-region-start ,reg))\n             (region-end  (evil-mc-get-region-end ,reg))\n             (region-type  (evil-mc-get-region-type ,reg)))\n         (ignore region-type)\n         ,form)\n     ,@body))" 1)
     ("(defmacro evil-mc-with-region-or-execute-macro (region add-register &rest body)\n  \"Execute BODY if there is a REGION.\nOtherwise, run `evil-mc-execute-macro' with ADD-REGISTER.\"\n  (declare (indent 2) (debug t))\n  `(evil-mc-with-region ,region\n       (progn ,@body)\n     (evil-mc-execute-macro ,add-register)))"
      "(defmacro evil-mc-with-region-or-execute-macro (reg add-register &rest body)\n  \"Execute BODY if REG, the current region, is non-nil.\nOtherwise, run `evil-mc-execute-macro' with ADD-REGISTER.\"\n  (declare (indent 2) (debug t))\n  `(evil-mc-with-region ,reg\n       (progn ,@body)\n     (evil-mc-execute-macro ,add-register)))" 1)
     ("(defun evil-mc-get-state-variables (evil-mc--handler)\n  \"Get all cursor variables required to hold state for HANDLER.\"\n  (let ((categories (evil-get-command-property evil-mc--handler :cursor-state)))"
      "(defun evil-mc-get-state-variables (handler)\n  \"Get all cursor variables required to hold state for HANDLER.\"\n  (let ((categories (evil-get-command-property handler :cursor-state)))" 1)
     ("(defun evil-mc-get-clear-variables (evil-mc--handler)\n  \"Get all cursor variables that should be cleared after HANDLER.\"\n  (let ((names (evil-get-command-property evil-mc--handler :cursor-clear)))"
      "(defun evil-mc-get-clear-variables (handler)\n  \"Get all cursor variables that should be cleared after HANDLER.\"\n  (let ((names (evil-get-command-property handler :cursor-clear)))" 1)
     ("(defun evil-mc-execute-for (cursor evil-mc--state-variables evil-mc--clear-variables)\n  \"Execute the current command for CURSOR in the context of EVIL-MC--STATE-VARIABLES and\nensure to set EVIL-MC--CLEAR-VARIABLES to nil after the execution is complete.\""
      "(defun evil-mc-execute-for (cursor state-variables _evil-mc--clear-variables)\n  \"Execute the current command for CURSOR in the context of\nSTATE-VARIABLES and ensure to set EVIL-MC--CLEAR-VARIABLES to nil after the\nexecution is complete.\"" 1)
     ("    (cl-progv\n        evil-mc--state-variables\n        (evil-mc-get-cursor-properties cursor evil-mc--state-variables)"
      "    (cl-progv\n        state-variables\n        (evil-mc-get-cursor-properties cursor state-variables)" 1)
     ("(cl-mapcan 'evil-mc-get-var-name-value evil-mc--state-variables)"
      "(cl-mapcan 'evil-mc-get-var-name-value state-variables)" 1)
     ("(handler (lambda () (funcall cmd data)))"
      "(_handler (lambda () (funcall cmd data)))" 1))
    ("evil-mc-command-record.el"
     ("  \"Return a pointer to `buffer-undo-list' recorded before the current command executed.\""
      "  \"Return a pointer to `buffer-undo-list' recorded before the current command\nexecuted.\"" 1)
     ("  \"Return a pointer to `buffer-undo-list' recorded after the current command executed.\""
      "  \"Return a pointer to `buffer-undo-list' recorded after the current command\nexecuted.\"" 1)
     ("  \"Return true if the current command has stored undo information in `buffer-undo-list'.\""
      "  \"Return true if the current command has stored undo information in\n`buffer-undo-list'.\"" 1))
    ("evil-mc-cursor-make.el"
     ("(let ((start (evil-mc-get-cursor-start cursor)))" "(let ((_start (evil-mc-get-cursor-start cursor)))" 1)
     ("(dotimes (i count)" "(dotimes (_i count)" 1)
     ("(dotimes (num (- (count-lines evil-visual-beginning evil-visual-end) 1))"
      "(dotimes (_num (- (count-lines evil-visual-beginning evil-visual-end) 1))" 2)
     ("  \"Delete the latest added cursor from `evil-mc-cursor-list' and remove its overlay.\nMove the point to its position.\""
      "  \"Delete the latest added cursor from `evil-mc-cursor-list' and remove its\noverlay.  Move the point to its position.\"" 1)
     ("  \"Set `evil-mc-pattern' to the text given by RANGE, optionally matching only WHOLE-WORDs.\""
      "  \"Set `evil-mc-pattern' to the text given by RANGE, optionally matching only\nWHOLE-WORDs.\"" 1)
     ("  \"Move the cursor to the end of the selected text or symbol at point and initialize `evil-mc-pattern'.\""
      "  \"Move the cursor to the end of the selected text or symbol at point and\ninitialize `evil-mc-pattern'.\"" 1)
     ("  \"Initialize `evil-mc-pattern', make a cursor at point, and go to the previous match.\""
      "  \"Initialize `evil-mc-pattern', make a cursor at point, and go to the\nprevious match.\"" 1))
    ("evil-mc-cursor-state.el"
     ("(defun evil-mc-put-cursor-kill-ring (cursor kill-ring)\n  \"Set the `kill-ring' for CURSOR to KILL-RING.\"\n  (evil-mc-put-cursor-property cursor 'kill-ring kill-ring))"
      "(defun evil-mc-put-cursor-kill-ring (cursor value)\n  \"Set the `kill-ring' for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property cursor 'kill-ring value))" 1)
     ("(defun evil-mc-put-cursor-kill-ring-yank-pointer (cursor kill-ring-yank-pointer)\n  \"Set the `kill-ring-yank-pointer' for CURSOR to KILL-RING-YANK-POINTER.\"\n  (evil-mc-put-cursor-property\n   cursor 'kill-ring-yank-pointer kill-ring-yank-pointer))"
      "(defun evil-mc-put-cursor-kill-ring-yank-pointer (cursor value)\n  \"Set the `kill-ring-yank-pointer' for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property\n   cursor 'kill-ring-yank-pointer value))" 1)
     ("(defun evil-mc-put-cursor-temporary-goal-column (cursor temporary-goal-column)\n  \"Set the `temporary-goal-column' for CURSOR to TEMPORARY-GOAL-COLUMN.\"\n  (evil-mc-put-cursor-property cursor 'temporary-goal-column temporary-goal-column))"
      "(defun evil-mc-put-cursor-temporary-goal-column (cursor value)\n  \"Set the `temporary-goal-column' for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property cursor 'temporary-goal-column value))" 1)
     ("(defun evil-mc-put-cursor-mark-ring (cursor mark-ring)\n  \"Set the `mark-ring' for CURSOR to MARK-RING.\"\n  (evil-mc-put-cursor-property cursor 'mark-ring mark-ring))"
      "(defun evil-mc-put-cursor-mark-ring (cursor value)\n  \"Set the `mark-ring' for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property cursor 'mark-ring value))" 1)
     ("(defun evil-mc-put-cursor-mark-active (cursor mark-active)\n  \"Set the `mark-active' for CURSOR to MARK-ACTIVE.\"\n  (evil-mc-put-cursor-property cursor 'mark-active mark-active))"
      "(defun evil-mc-put-cursor-mark-active (cursor value)\n  \"Set the `mark-active' for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property cursor 'mark-active value))" 1)
     ("(defun evil-mc-put-cursor-evil-markers-alist (cursor evil-markers-alist)\n  \"Set the evil-markers-alist for CURSOR to EVIL-MARKERS-ALIST.\"\n  (evil-mc-put-cursor-property cursor 'evil-markers-alist evil-markers-alist))"
      "(defun evil-mc-put-cursor-evil-markers-alist (cursor value)\n  \"Set the evil-markers-alist for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property cursor 'evil-markers-alist value))" 1)
     ("(defun evil-mc-put-cursor-evil-jump-list (cursor evil-jump-list)\n  \"Set the evil-jump-list for CURSOR to EVIL-JUMP-LIST.\"\n  (evil-mc-put-cursor-property cursor 'evil-jump-list evil-jump-list))"
      "(defun evil-mc-put-cursor-evil-jump-list (cursor value)\n  \"Set the evil-jump-list for CURSOR to VALUE.\"\n  (evil-mc-put-cursor-property cursor 'evil-jump-list value))" 1))
    ("evil-mc-scratch.el"
     ("(lambda (cursor)" "(lambda (_cursor)" 1))
    ("evil-mc.el"
     ("(define-globalized-minor-mode global-evil-mc-mode\n  evil-mc-mode evil-mc-initialize)"
      "(define-globalized-minor-mode global-evil-mc-mode\n  evil-mc-mode evil-mc-initialize\n  :group 'evil-mc)" 1)
     ("  (defadvice evil-repeat-keystrokes (before evil-mc-repeat-keystrokes (flag) activate)\n    (evil-mc-save-keys-motion flag))\n  (defadvice evil-repeat-motion (before evil-mc-repeat-motion (flag) activate)\n    (evil-mc-save-keys-operator flag))\n  (when evil-mc-undo-cursors-on-keyboard-quit\n    (defadvice keyboard-quit (before evil-mc-keyboard-quit activate)\n      (evil-mc-undo-all-cursors))))"
      "  ;; defadvice stays: teardown removes these with ad-remove-advice.\n  (with-no-warnings\n    (defadvice evil-repeat-keystrokes (before evil-mc-repeat-keystrokes (flag) activate)\n      (evil-mc-save-keys-motion flag))\n    (defadvice evil-repeat-motion (before evil-mc-repeat-motion (flag) activate)\n      (evil-mc-save-keys-operator flag))\n    (when evil-mc-undo-cursors-on-keyboard-quit\n      (defadvice keyboard-quit (before evil-mc-keyboard-quit activate)\n        (evil-mc-undo-all-cursors)))))" 1))))

(defun multi-cursor/--edit-text (old new count file)
  "Replace COUNT occurrences of OLD with NEW in the current buffer.
Skip the edit when NEW is already in place; signal an error when neither matches."
  (let ((found 0))
    (save-excursion
      (goto-char (point-min))
      (while (search-forward old nil t)
        (setq found (1+ found))))
    (cond ((= found count)
           (save-excursion
             (goto-char (point-min))
             (while (search-forward old nil t)
               (replace-match new t t))))
          ((and (= found 0)
                (save-excursion
                  (goto-char (point-min))
                  (search-forward new nil t)))
           nil)
          (t (error "%s: expected %d of %S, found %d" file count old found)))))

(defun multi-cursor/--insert-declarations (declarations file)
  "Insert the DECLARATIONS missing from FILE after its `;;; Code:' line."
  (let ((missing
         (seq-remove
          (lambda (form)
            (save-excursion
              (goto-char (point-min))
              (re-search-forward
               (concat "^" (regexp-quote (prin1-to-string form)) "$") nil t)))
          declarations)))
    (when missing
      (goto-char (point-min))
      (unless (re-search-forward "^;;; Code:[ \t]*$" nil t)
        (error "Cannot locate the code section in %s" file))
      (end-of-line)
      (insert "\n\n;; Declarations for symbols defined elsewhere; these only inform the compiler.\n"
              (mapconcat #'prin1-to-string missing "\n")))))

(defun multi-cursor/--patch-file (path declarations edits)
  "Apply EDITS, then add DECLARATIONS, to PATH; rewrite PATH only if it changed."
  (with-temp-buffer
    (insert-file-contents path)
    (let ((original (buffer-string)))
      (dolist (edit edits)
        (multi-cursor/--edit-text (nth 0 edit) (nth 1 edit) (nth 2 edit) path))
      (multi-cursor/--insert-declarations declarations path)
      (unless (string= original (buffer-string))
        (write-region (point-min) (point-max) path nil 'silent)))))

(defun multi-cursor/patch-evil-mc (&optional directory)
  "Patch the evil-mc sources in DIRECTORY, which defaults to `default-directory'.
Text already in place is left alone, so running the patch again changes nothing."
  (let* ((directory (or directory default-directory))
         (files (delete-dups
                 (append (mapcar #'car multi-cursor/evil-mc-declarations)
                         (mapcar #'car multi-cursor/evil-mc-edits)))))
    (dolist (file files)
      (let ((path (expand-file-name file directory)))
        (unless (file-exists-p path)
          (error "Missing evil-mc source: %s" path))
        (multi-cursor/--patch-file
         path
         (cdr (assoc file multi-cursor/evil-mc-declarations))
         (cdr (assoc file multi-cursor/evil-mc-edits)))))))

;;; patch-evil-mc.el ends here

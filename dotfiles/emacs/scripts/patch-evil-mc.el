;;; patch-evil-mc.el --- Declarations for evil-mc's cross-file references -*- lexical-binding: t; -*-

;; Run against the installed evil-mc checkout (package.el archive install):
;; emacs --batch -Q -l /path/to/patch-evil-mc.el -f multi-cursor/patch-evil-mc
;; Declarations must be in the source, not the parent Emacs process, because
;; asynchronous native-compilation workers do not load this configuration.

(defconst multi-cursor/evil-mc-declarations
  '(("evil-mc-command-execute.el"
     (declare-function evil-paredit-yank "ext:evil-paredit")
     (declare-function evil-exchange "ext:evil-exchange")
     (declare-function evil-surround-region "ext:evil-surround")
     (declare-function evil-commentary "ext:evil-commentary")
     (declare-function evil-snipe-repeat "ext:evil-snipe"))
    ("evil-mc-command-record.el"
     (declare-function evil-mc-clear-command "evil-mc-vars" ())
     (declare-function evil-mc-clear-recording-command "evil-mc-vars" ())
     (declare-function evil-mc-clear-command-count "evil-mc-vars" ())
     (declare-function evil-mc-known-command-p "evil-mc-vars" (cmd))
     (declare-function evil-mc-recording-command-p "evil-mc-vars" ())
     (declare-function evil-mc-executing-command-p "evil-mc-vars" ())
     (declare-function evil-mc-recording-debug-p "evil-mc-vars" ())
     (declare-function evil-mc-has-cursors-p "evil-mc-vars" ()))
    ("evil-mc-common.el"
     (declare-function evil-mc-silence-errors-p "evil-mc-vars" ()))
    ("evil-mc-cursor-make.el"
     (declare-function evil-mc-execute-for-all-cursors "evil-mc-command-execute" (cmd))
     (declare-function evil-visual-rotate "ext:evil")
     (declare-function evil-force-normal-state "ext:evil")
     (declare-function evil-ex-find-next "ext:evil")
     (declare-function evil-inner-symbol "ext:evil")
     (declare-function evil-ex-make-search-pattern "ext:evil"))
    ("evil-mc-scratch.el"
     (declare-function evil-mc-execute-for-all-cursors "evil-mc-command-execute" (cmd)))
    ("evil-mc-undo.el"
     (declare-function evil-mc-get-command-undo-list-pointer-pre "evil-mc-command-record" ()))
    ("evil-mc-vars.el"
     (declare-function evil-mc-message "evil-mc-common" (format-string &rest args)))))

(defun multi-cursor/patch-evil-mc (&optional directory)
  "Add missing cross-file declarations to evil-mc sources in DIRECTORY.
DIRECTORY defaults to `default-directory'.  Existing declarations are left
intact, and a file that already has every declaration is not rewritten."
  (let ((directory (or directory default-directory)))
    (dolist (entry multi-cursor/evil-mc-declarations)
      (let ((file (expand-file-name (car entry) directory))
            missing)
        (unless (file-exists-p file)
          (error "Missing evil-mc source: %s" file))
        (with-temp-buffer
          (insert-file-contents file)
          (dolist (declaration (cdr entry))
            (goto-char (point-min))
            (unless (re-search-forward
                     (concat "^(declare-function[ \t\n]+"
                             (regexp-quote (symbol-name (cadr declaration)))
                             "\\_>")
                     nil t)
              (push declaration missing)))
          (when missing
            (goto-char (point-min))
            (unless (re-search-forward "^;;; Code:[ \t]*$" nil t)
              (error "Cannot locate the code section in %s" file))
            (end-of-line)
            (insert "\n\n;; Cross-file references; keep them unloaded during compilation.\n"
                    (mapconcat #'prin1-to-string (nreverse missing) "\n"))
            (write-region (point-min) (point-max) file nil 'silent)))))))

;;; patch-evil-mc.el ends here

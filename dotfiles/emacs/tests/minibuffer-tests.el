;;; minibuffer-tests.el --- Completion session regressions -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(defun config-test/record-vertico-session (command input)
  "Exercise the configured recording hook for COMMAND with INPUT.
Batch Emacs reads prompts from stdin, so simulate the input reader while
using the extension's real buffer-local command and exit hooks."
  (with-temp-buffer
    (let ((this-command command))
      (setq-local vertico--input (cons input (length input)))
      (funcall (car (memq #'vertico-repeat-save minibuffer-setup-hook)))
      (should (local-variable-p 'post-command-hook))
      (should (local-variable-p 'minibuffer-exit-hook))
      (cl-letf (((symbol-function 'minibuffer-contents-no-properties)
                 (lambda () input)))
        (dolist (hook '(post-command-hook minibuffer-exit-hook))
          ;; Skip the `t' sentinel for global hooks: only the recorder's
          ;; local callbacks belong to this simulated completion session.
          (dolist (function (symbol-value hook))
            (unless (eq function t) (funcall function))))))))

(ert-deftest config-test/vertico-repeat-bindings-and-history ()
  (should (eq (key-binding (kbd "M-R")) #'vertico-repeat))
  (should (eq (lookup-key vertico-map (kbd "C-r")) #'vertico-repeat-select))
  (should (eq (lookup-key minibuffer-local-map (kbd "M-r")) #'consult-history))
  (should (eq (lookup-key vertico-map (kbd "RET")) #'vertico-directory-enter))
  (should (memq #'vertico-repeat-save minibuffer-setup-hook))
  (should (memq 'vertico-repeat-history savehist-additional-variables)))

(ert-deftest config-test/vertico-repeat-records-sessions-and-keeps-default-filters ()
  (require 'vertico-repeat)
  (let ((vertico-repeat-history nil)
        (savehist-minibuffer-history-variables nil))
    (config-test/record-vertico-session 'consult-line "needle")
    (should (equal vertico-repeat-history '((consult-line "needle"))))
    (config-test/record-vertico-session 'consult-line "needle")
    (should (= (length vertico-repeat-history) 1))
    (config-test/record-vertico-session 'consult-line "")
    (config-test/record-vertico-session 'execute-extended-command "find-file")
    (should (equal vertico-repeat-history '((consult-line "needle"))))
    ;; Ordinary buffers do not get the recorder's local timer/exit hooks.
    (with-temp-buffer
      (vertico-repeat-save)
      (should-not (local-variable-p 'minibuffer-exit-hook)))))

(ert-deftest config-test/vertico-repeat-history-survives-savehist-round-trip ()
  (require 'vertico-repeat)
  (config-test/with-directory
    (let ((savehist-file (expand-file-name "history" root))
          (savehist-additional-variables '(vertico-repeat-history))
          (savehist-minibuffer-history-variables nil)
          (savehist-ignored-variables nil)
          (savehist-last-checksum nil)
          (vertico-repeat-history '((consult-line "needle")
                                   (consult-recent-file "notes"))))
      (savehist-save)
      (setq vertico-repeat-history nil)
      (load savehist-file nil 'nomessage)
      (should (equal vertico-repeat-history
                     '((consult-line "needle")
                       (consult-recent-file "notes")))))))

(ert-deftest config-test/vertico-repeat-replays-without-changing-global-hooks ()
  (require 'vertico-repeat)
  (with-temp-buffer
    (let ((vertico-repeat-history '((consult-line "needle")))
          (setup-hooks minibuffer-setup-hook)
          replayed)
      (cl-letf (((symbol-function 'command-execute)
                 (lambda (command &rest _)
                   (should (eq command #'consult-line))
                   (should (eq this-command #'consult-line))
                   (should-not (equal minibuffer-setup-hook setup-hooks))
                   (setq replayed t))))
        (vertico-repeat)
        (should replayed)
        (should (equal minibuffer-setup-hook setup-hooks))))))

(ert-deftest config-test/vertico-file-input-literal-versus-selected-candidate ()
  (should (eq (lookup-key vertico-map (kbd "M-RET")) #'vertico-exit-input))
  ;; Batch Emacs reads prompts from stdin, so simulate the minibuffer contents
  ;; while exercising the configured bindings and Vertico's real exit commands.
  (dolist (case '(("RET" . "plt-plan.org") ("M-RET" . "plan.org")))
    (with-temp-buffer
      (insert "plan.org")
      (let ((vertico--index 0)
            (vertico--candidates '("plt-plan.org"))
            (vertico--total 1)
            (vertico--base "")
            (vertico--metadata '(metadata (category . file)))
            (minibuffer--require-match nil)
            (current-prefix-arg nil)
            accepted)
        (cl-letf (((symbol-function 'minibuffer-contents-no-properties)
                   (lambda () (buffer-string)))
                  ((symbol-function 'delete-minibuffer-contents) #'erase-buffer)
                  ((symbol-function 'exit-minibuffer)
                   (lambda () (setq accepted (buffer-string)))))
          (call-interactively (lookup-key vertico-map (kbd (car case))))
          (should (equal accepted (cdr case))))))))

(defun config-test/shared-keys (action state)
  "Return the keys ACTION lists for STATE in dotfiles/motion/keys.json."
  (cdr (assq state (cdr (assq action (keys/read-motion-file))))))

(ert-deftest config-test/minibuffer-ctrl-q-keys-match-the-shared-file ()
  "Shared clear is C-g and quit is C-q; the minibuffer clears or aborts on C-q."
  (should (equal (config-test/shared-keys 'clear 'default) '("C-g")))
  (should (equal (config-test/shared-keys 'quit 'default) '("C-q")))
  (should (eq (lookup-key minibuffer-local-map (kbd "C-q")) #'minibuffer/clear-or-abort)))

(ert-deftest config-test/minibuffer-ctrl-q-clears-text-then-aborts ()
  "C-q clears the input when it has text, and aborts the prompt when it is empty."
  (let ((cleared nil) (aborted nil))
    (cl-letf (((symbol-function 'minibuffer-contents) (lambda () "abc"))
              ((symbol-function 'delete-minibuffer-contents) (lambda () (setq cleared t)))
              ((symbol-function 'abort-recursive-edit) (lambda () (setq aborted t))))
      (minibuffer/clear-or-abort))
    (should cleared)
    (should-not aborted))
  (let ((cleared nil) (aborted nil))
    (cl-letf (((symbol-function 'minibuffer-contents) (lambda () ""))
              ((symbol-function 'delete-minibuffer-contents) (lambda () (setq cleared t)))
              ((symbol-function 'abort-recursive-edit) (lambda () (setq aborted t))))
      (minibuffer/clear-or-abort))
    (should-not cleared)
    (should aborted)))

(provide 'minibuffer-tests)
;;; minibuffer-tests.el ends here

(defun config-test/completion-keys (action)
  "Return the completion keys ACTION lists in dotfiles/motion/keys.json."
  (cdr (assq 'completion (cdr (assq action (keys/read-motion-file))))))

(ert-deftest config-test/completion-next-and-previous-are-c-n-and-c-p ()
  "C-n and C-p move through Vertico's candidates; TAB accepts one; RET submits (keys.json, state completion)."
  (should (eq (command-remapping 'next-line nil (list vertico-map)) 'vertico-next))
  (should (eq (command-remapping 'previous-line nil (list vertico-map)) 'vertico-previous))
  (should (eq (lookup-key vertico-map (kbd "TAB")) #'completion/minibuffer-tab))
  (should-not (eq (lookup-key vertico-map (kbd "C-j")) #'vertico-next))
  (should (eq (lookup-key vertico-map (kbd "RET")) #'vertico-directory-enter)))

(ert-deftest config-test/minibuffer-tab-accepts-a-shown-candidate-and-completes-otherwise ()
  (let (inserted completed)
    (cl-letf (((symbol-function 'vertico-insert) (lambda () (interactive) (setq inserted t)))
              ((symbol-function 'minibuffer-complete) (lambda () (interactive) (setq completed t))))
      (let ((vertico--total 2))
        (completion/minibuffer-tab))
      (should inserted)
      (should-not completed)
      (setq inserted nil)
      (let ((vertico--total 0))
        (completion/minibuffer-tab))
      (should-not inserted)
      (should completed))))

(ert-deftest config-test/completion-keys-match-the-shared-file ()
  "The completion keys in dotfiles/motion/keys.json are the keys the lists bind."
  (should (equal (config-test/completion-keys 'completion-next) '("C-n")))
  (should (equal (config-test/completion-keys 'completion-previous) '("C-p")))
  (should (equal (config-test/completion-keys 'completion-accept) '("<tab>")))
  (should (equal (config-test/completion-keys 'completion-cancel) '("C-g")))
  (should (eq (lookup-key vertico-map (kbd "TAB")) #'completion/minibuffer-tab)))

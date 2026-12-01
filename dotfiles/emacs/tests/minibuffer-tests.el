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

(defun config-test/minibuffer-keys (action)
  "Return the minibuffer keys ACTION lists in dotfiles/motion/keys.json."
  (cdr (assq 'minibuffer (cdr (assq action (evil/read-motion-keys))))))

(ert-deftest config-test/minibuffer-ctrl-q-keys-match-the-shared-file ()
  "C-q is clear and quit in every minibuffer, as keys.json says."
  (should (equal (config-test/minibuffer-keys 'clear) '("C-q")))
  (should (equal (config-test/minibuffer-keys 'quit) '("C-q")))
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
  (cdr (assq 'completion (cdr (assq action (evil/read-motion-keys))))))

(ert-deftest config-test/completion-next-and-previous-stay-on-c-n-and-c-p ()
  "C-n and C-p select next and previous; C-j and C-k do not."
  (should (eq (command-remapping 'next-line nil (list vertico-map)) 'vertico-next))
  (should (eq (command-remapping 'previous-line nil (list vertico-map)) 'vertico-previous))
  (should (eq (command-remapping 'next-line nil (list corfu-map)) 'corfu-next))
  (should (eq (command-remapping 'previous-line nil (list corfu-map)) 'corfu-previous))
  (should-not (memq (lookup-key corfu-map (kbd "C-j")) '(corfu-next corfu-previous)))
  (should-not (memq (lookup-key corfu-map (kbd "C-k")) '(corfu-next corfu-previous)))
  (should-not (memq (lookup-key vertico-map (kbd "C-k")) '(vertico-next vertico-previous)))
  (should (eq (lookup-key vertico-map (kbd "C-j")) #'exit-minibuffer)))

(ert-deftest config-test/completion-half-page-keys ()
  "C-d and C-u page the candidate list in Vertico and Corfu."
  (should (eq (lookup-key vertico-map (kbd "C-d")) #'completion/vertico-half-page-down))
  (should (eq (lookup-key vertico-map (kbd "C-u")) #'completion/vertico-half-page-up))
  (should (eq (lookup-key corfu-map (kbd "C-d")) #'completion/corfu-half-page-down))
  (should (eq (lookup-key corfu-map (kbd "C-u")) #'completion/corfu-half-page-up)))

(ert-deftest config-test/vertico-half-page-moves-half-the-list-when-shown ()
  (let ((vertico--total 30) (seen nil))
    (cl-letf (((symbol-function 'vertico-next) (lambda (&optional n) (setq seen n))))
      (completion/vertico-half-page-down))
    (should (= seen (/ vertico-count 2)))))

(ert-deftest config-test/vertico-half-page-falls-back-without-candidates ()
  "With no candidates shown, C-d still deletes forward."
  (let ((vertico--total 0))
    (with-temp-buffer
      (insert "abc")
      (goto-char (point-min))
      (completion/vertico-half-page-down)
      (should (equal (buffer-string) "bc")))))

(ert-deftest config-test/corfu-half-page-moves-half-the-popup ()
  (let ((seen nil))
    (cl-letf (((symbol-function 'corfu-next) (lambda (&optional n) (setq seen n))))
      (completion/corfu-half-page-down))
    (should (= seen (/ corfu-count 2)))))

(ert-deftest config-test/corfu-half-page-keys-stay-in-the-popup ()
  "With Corfu mode on and no popup shown, C-d keeps its global meaning."
  (with-temp-buffer
    (text-mode)
    (evil-local-mode -1)
    (corfu-mode 1)
    (should (eq (key-binding (kbd "C-d")) #'delete-char))))

(ert-deftest config-test/completion-keys-match-the-shared-file ()
  "The completion keys in dotfiles/motion/keys.json are the keys the lists bind."
  (should (equal (config-test/completion-keys 'completion-next) '("C-n")))
  (should (equal (config-test/completion-keys 'completion-previous) '("C-p")))
  (should (equal (config-test/completion-keys 'completion-half-page-down) '("C-d")))
  (should (equal (config-test/completion-keys 'completion-half-page-up) '("C-u")))
  (should (eq (lookup-key vertico-map (kbd "C-d")) #'completion/vertico-half-page-down)))

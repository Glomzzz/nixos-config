;;; nushell-tests.el --- Nushell language support regressions -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(ert-deftest config-test/nushell-opens-without-grammar-before-install-prompt ()
  (let ((treesit-auto-install 'prompt)
        prompts)
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil))
              ((symbol-function 'y-or-n-p)
               (lambda (prompt) (push prompt prompts) nil)))
      (config-test/with-language-file "sample.nu" "let x = 1\n"
        (should (eq major-mode 'nushell-mode))
        (should (derived-mode-p 'prog-mode))
        (should-not (treesit-parser-list))
        (should (= (length prompts) 1))
        (should (string-match-p "\\bnu\\b" (car prompts)))))))

(ert-deftest config-test/nushell-opens-with-grammar ()
  (let ((ready (treesit-ready-p 'nu t))
        (treesit-auto-install nil))
    (when (getenv "EMACS_TEST_REQUIRE_GRAMMARS") (should ready))
    (skip-unless ready)
    (config-test/with-language-file "sample.nu" "let x = 1\n"
      (should (eq major-mode 'nushell-ts-mode))
      (should (memq 'nu (mapcar #'treesit-parser-language
                                (treesit-parser-list)))))))

(ert-deftest config-test/nushell-package-loading-keeps-safe-association ()
  (require 'nushell-ts-mode)
  (let ((treesit-auto-install nil))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil)))
      (config-test/with-language-file "sample.nu" "let x = 1\n"
        (should (eq major-mode 'nushell-mode))))))

(ert-deftest config-test/nushell-toolchain-registration ()
  (require 'eglot)
  (require 'apheleia)
  (dolist (mode '(nushell-mode nushell-ts-mode))
    (should (equal (alist-get mode eglot-server-programs)
                   '("nu" "--lsp")))
    (should (eq (alist-get mode apheleia-mode-alist) 'nufmt)))
  (should (equal (alist-get 'nufmt apheleia-formatters)
                 '("nufmt" "--stdin")))
  (let ((config (alist-get 'nushell debug/dape-language-configs)))
    (should (equal (plist-get config 'modes)
                   '(nushell-mode nushell-ts-mode)))
    (should (equal (plist-get config 'command) "nu"))
    (should (equal (plist-get config 'command-args) '("--dap")))
    (should (equal (plist-get config :request) "launch"))))

(ert-deftest config-test/nushell-nufmt-formats-stdin ()
  (skip-unless (executable-find "nufmt"))
  (with-temp-buffer
    (insert "let   x   =  1\n")
    (goto-char (point-min))
    (let ((status (call-process-region (point-min) (point-max)
                                       "nufmt" t t nil "--stdin")))
      (should (zerop status))
      (should (equal (buffer-string) "let x = 1\n")))))

(provide 'nushell-tests)
;;; nushell-tests.el ends here

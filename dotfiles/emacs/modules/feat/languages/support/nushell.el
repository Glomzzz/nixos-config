;;; nushell.el --- Nushell language support -*- lexical-binding: t; -*-

(require 'packages)

(defvar eglot-server-programs)
(defvar apheleia-formatters)
(defvar apheleia-mode-alist)

;; `treesit-auto' supplies the grammar source and remaps `nushell-mode' to
;; `nushell-ts-mode' once the `nu' grammar is installed.
(treesit/register-language 'nu)

(packages/declare 'nushell-mode)
(use-package nushell-mode
  :ensure nil
  :mode "\\.nu\\'"
  :hook (nushell-mode . eglot-ensure))

(packages/declare 'nushell-ts-mode)
(use-package nushell-ts-mode
  :ensure nil
  :hook (nushell-ts-mode . eglot-ensure)
  :config
  ;; The package adds a direct .nu association when loaded.  Keep the fallback
  ;; first so a missing grammar still opens the grammar-free mode.
  (setq auto-mode-alist
        (cons '("\\.nu\\'" . nushell-mode)
              (assoc-delete-all "\\.nu\\'" auto-mode-alist))))

(with-eval-after-load 'eglot
  (dolist (mode '(nushell-mode nushell-ts-mode))
    (setf (alist-get mode eglot-server-programs)
          '("nu" "--lsp"))))

;; Nushell's language server has no formatting provider.  Let Apheleia own
;; save-time formatting so `lsp/format-on-save' never waits on Eglot.
(defun nushell/configure-apheleia ()
  "Use nufmt for Nushell buffers when Eglot is not formatting them."
  (setf (alist-get 'nufmt apheleia-formatters)
        '("nufmt" "--stdin"))
  (setf (alist-get 'nushell-mode apheleia-mode-alist) 'nufmt)
  (setf (alist-get 'nushell-ts-mode apheleia-mode-alist) 'nufmt))

(with-eval-after-load 'apheleia
  (nushell/configure-apheleia))

(debug/register-config
 'nushell
 '(modes (nushell-mode nushell-ts-mode)
   ensure dape-ensure-command
   command "nu"
   command-args ("--dap")
   :type "nu"
   :request "launch"
   :cwd dape-cwd
   :program dape-buffer-default))

;;; nushell.el ends here

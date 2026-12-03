;;; help.el --- Rich, on-demand Emacs Lisp help -*- lexical-binding: t; -*-

(require 'packages)

;; Keep inspection lazy and use only Helpful's public commands.  Help lives on F1
;; (C-h moves the cursor left).  The original describe commands remain available
;; through C-SPC SPC for ordinary built-in help.
(packages/declare 'helpful)
(use-package helpful
  :ensure nil
  :bind (("<f1> f" . helpful-callable)
         ("<f1> v" . helpful-variable)
         ("<f1> k" . helpful-key)
         ("<f1> x" . helpful-command)
         ("<f1> ." . helpful-at-point)))

;;; help.el ends here

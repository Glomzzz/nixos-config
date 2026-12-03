;;; multi-cursor.el --- Multiple cursors under C-SPC M -*- lexical-binding: t; -*-

(require 'packages)

;; multiple-cursors replaces evil-mc (plan D8).  Its commands live under C-SPC M
;; (leader.el).
(packages/declare 'multiple-cursors)
(use-package multiple-cursors
  :ensure nil
  :defer t)

;;; multi-cursor.el ends here

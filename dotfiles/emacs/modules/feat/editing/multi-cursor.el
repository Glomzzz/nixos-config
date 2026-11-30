;;; multi-cursor.el --- Multiple cursors with evil-mc -*- lexical-binding: t; -*-

(require 'packages)

;; evil-mc replaces multiple-cursors (D4, D5, D6).  Its cursor commands live
;; under SPC M (leader.el).  C-n and C-p step matches only while cursors exist,
;; through evil/next-match, which falls back to line motion otherwise.
(packages/declare 'evil-mc)
(use-package evil-mc
  :ensure nil
  :after evil
  :config
  (global-evil-mc-mode 1)
  (with-eval-after-load 'evil-mc
    ;; Replace evil-mc's default keys with the approved ones.
    (dolist (state '(normal visual))
      (evil-define-key* state evil-mc-key-map
                        (kbd "C-n") #'evil/next-match
                        (kbd "C-p") #'evil/previous-match
                        (kbd "C-S-n") #'evil-mc-skip-and-goto-next-match
                        (kbd "C-S-p") #'evil-mc-skip-and-goto-prev-match
                        ;; nil removes evil-mc's default keys without blocking other maps:
                        ;; `undefined' here would shadow every chord under the same prefix.
                        (kbd "C-t") nil
                        (kbd "M-n") nil
                        (kbd "M-p") nil
                        (kbd "gr") nil))))

;;; multi-cursor.el ends here

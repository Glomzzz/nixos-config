;;; local-keys.el --- Org commands under C-SPC , -*- lexical-binding: t; -*-

;; Org and Markdown share the document keys under C-SPC , (see
;; plans/non-modal-emacs-keys.md).  The Org-only keys sit beside them.  Each
;; binding lives in Org's own map.

(defun org/emphasize-bold () "Bold the region or word at point." (interactive) (org-emphasize ?*))
(defun org/emphasize-italic () "Italicize the region or word at point." (interactive) (org-emphasize ?/))
(defun org/emphasize-code () "Mark the region or word at point as inline code." (interactive) (org-emphasize ?~))

(defun org/set-heading-level (level)
  "Promote or demote the current heading until it is at LEVEL."
  (interactive "p")
  (unless (org-at-heading-p) (user-error "Not on a heading"))
  (while (< (org-current-level) level) (org-demote))
  (while (> (org-current-level) level) (org-promote)))

(with-eval-after-load 'org
  (leader/define-local org-mode-map
    '(("b" . org/emphasize-bold)
      ("i" . org/emphasize-italic)
      ("c" . org/emphasize-code)
      ("h" . org-insert-heading-respect-content)
      ("1" . (lambda () (interactive) (org/set-heading-level 1)))
      ("2" . (lambda () (interactive) (org/set-heading-level 2)))
      ("3" . (lambda () (interactive) (org/set-heading-level 3)))
      ("4" . (lambda () (interactive) (org/set-heading-level 4)))
      ("m" . org-insert-item)
      ("l" . org-insert-link)
      ("f" . org-footnote-action)
      ("n" . org-next-visible-heading)
      ("p" . org-previous-visible-heading)
      ("z" . org-cycle)
      ("t" . org-todo)
      ("+" . org-priority-up)
      ("-" . org-priority-down)
      ("T" . org-set-tags-command)
      ("s" . org-schedule)
      ("d" . org-deadline)
      ("O" . org-clock-in)
      ("o" . org-clock-out)
      ("r" . org-refile)
      ("a" . org-archive-subtree)
      ("B" . org-cite-insert)
      ("I" . org-id-get-create)
      ("N" . org-roam-tag-add)
      ("A" . org-roam-alias-add))))

;; Org's own C-c prefix moves under SPC , so C-c copies in Org buffers too.
(with-eval-after-load 'org
  (leader/move-c-prefix org-mode-map))

;;; local-keys.el ends here

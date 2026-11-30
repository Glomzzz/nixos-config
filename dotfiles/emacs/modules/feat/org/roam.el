;;; roam.el --- Org-roam note graph -*- lexical-binding: t; -*-

(require 'packages)

;; Notes live under `org-directory'.  The database path is kept in the cache
;; root by `cache/configure-state-paths', not in this repository.
(packages/declare 'org-roam)
(use-package org-roam
  :ensure nil
  :defer t
  :custom
  (org-roam-directory (expand-file-name "roam/" org-directory))
  (org-roam-capture-templates
   '(("d" "default" plain "%?"
      :if-new
      (file+head "${slug}-%<%Y%m%d%H%M%S>.org"
                 "#+title: ${title}\n#+date: %u\n#+last_modified: \n\n")
      :immediate-finish t)))
  :after hydra
  ;; SPC O n groups the note commands.  Commands that need an Org node (ID,
  ;; tags, alias) are mode-local under SPC , in Org buffers.
  :hydra (hydra-org-roam
          (:color blue :hint nil)
          "
 _f_: find note  _c_: capture note  _i_: insert link  _l_: backlinks  _s_: sync database  _q_: quit"
          ("f" org-roam-node-find)
          ("c" org-roam-capture)
          ("i" org-roam-node-insert)
          ("l" org-roam-buffer-toggle)
          ("s" org-roam-db-sync)
          ("q" nil "quit"))
  :config
  ;; The database indexes the notes directory.  When that directory does not
  ;; exist yet, syncing would signal an error during startup, so skip it.
  ;; `org-roam-db-autosync-mode' replaces the obsolete `org-roam-setup' alias.
  (when (file-directory-p org-roam-directory)
    (org-roam-db-autosync-mode 1)))

;;; roam.el ends here

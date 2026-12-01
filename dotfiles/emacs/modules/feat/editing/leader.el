;;; leader.el --- Topic-based SPC leader for Evil -*- lexical-binding: t; -*-

(require 'packages)

;; Groups follow plans/evil-mode.md.  Each key is bound to a command or to a
;; menu that already exists; sub-keys live in the group that owns them.  Modes
;; add their own commands under SPC , (see the mode files).
(defvar leader/map (make-sparse-keymap)
  "Topic groups under SPC in Evil Normal, Visual, and Motion states.")

(defconst leader/bindings
  '(;; Commands: M-x is removed everywhere, so SPC SPC runs it.
    ("SPC" . execute-extended-command)
    ;; Buffers
    ("b b" . consult-buffer)
    ("b i" . ibuffer)
    ("b I" . hydra-ibuffer-action/body)
    ("b k" . kill-buffer)
    ("b r" . hydra-buffers/body)
    ("b o" . consult-buffer-other-window)
    ("b f" . consult-buffer-other-frame)
    ("b t" . consult-buffer-other-tab)
    ;; Windows: the existing menu keeps its keys.
    ("w" . hydra-window/body)
    ;; Bookmarks
    ("m m" . consult-bookmark)
    ("m s" . bookmark-set)
    ("m l" . bookmark-bmenu-list)
    ;; Files and directories
    ("f f" . find-file)
    ("f s" . save-buffer)
    ("f w" . write-file)
    ("f r" . consult-recent-file)
    ("f d" . dirvish-dwim)
    ;; Up from a file: plain dired on its folder, the file selected.
    ("f u" . dired-jump)
    ("f F" . funcs/format-buffer)
    ;; Projects (Projectile); e is envrc, added in projects.el.
    ("p" . projectile-command-map)
    ;; Yank history and registers (were M-y, M-#, M-', C-M-#).
    ("y" . consult-yank-pop)
    ("r l" . consult-register-load)
    ("r s" . consult-register-store)
    ("r r" . consult-register)
    ;; Profiler
    ("P" . hydra-profiler/body)
    ;; Tasks and terminals
    ("t d" . task-dashboard)
    ("t r" . task-dashboard-run-shell-command)
    ("t k" . mounts/cancel-background-operation)
    ("/" . vterm-other-window)
    ;; Search: SPC s s starts the search that fits the current buffer.
    ("s s" . leader/search-start)
    ("s f" . fff/grep)
    ("s F" . fff-find-file)
    ("s o" . org-search-view)
    ("s i" . consult-info)
    ;; Goto: jumps to places, definitions, and compilation errors.
    ("g l" . consult-line)
    ("g L" . consult-line-multi)
    ("g g" . consult-goto-line)
    ("g o" . consult-outline)
    ("g i" . consult-imenu)
    ("g I" . consult-imenu-multi)
    ("g r" . consult-grep-match)
    ("g m" . consult-mark)
    ("g k" . consult-global-mark)
    ("g e" . consult-compile-error)
    ("g f" . consult-flymake)
    ("g d" . eglot-ui/peek-definition)
    ("g R" . eglot-ui/peek-references)
    ("g t" . eglot-find-typeDefinition)
    ("g D" . eglot-find-implementation)
    ("g s" . consult-eglot-symbols)
    ("g h" . reading/highlights)
    ("g E j" . next-error)
    ("g E k" . previous-error)
    ("g E K" . first-error)
    ("g E J" . last-error)
    ;; Code
    ("c a" . eglot-code-actions)
    ("c h" . eldoc-print-current-symbol-info)
    ("c H" . eldoc-doc-buffer)
    ("c R" . eglot-rename)
    ("c e" . flymake-show-buffer-diagnostics)
    ("c E" . flymake-show-project-diagnostics)
    ("c c" . eglot-reconnect)
    ;; Compilation
    ("C r" . compile)
    ("C g" . recompile)
    ("C s" . kill-compilation)
    ;; Multiple cursors
    ("M a" . evil-mc-make-all-cursors)
    ("M i" . evil-mc-make-cursor-in-visual-selection-beg)
    ("M e" . evil-mc-make-cursor-in-visual-selection-end)
    ("M s" . evil-mc-pause-cursors)
    ("M h" . evil-mc-make-cursor-here)
    ("M r" . evil-mc-resume-cursors)
    ;; Help
    ("h c" . consult-complex-command)
    ("h m" . consult-man)
    ("h i" . info)
    ("h ?" . consult-mode-command)
    ;; Jujutsu: the only version-control group.
    ("j l" . majutsu-log)
    ("j d" . majutsu-dispatch)
    ;; Org
    ("O a" . hydra-org-agenda/body)
    ("O c" . org-capture)
    ("O n" . org/roam-menu)
    ("O b" . org/citar-menu)
    ;; Undo history (text undo is C-z and C-S-z)
    ("u u" . undo-tree-visualize)
    ("u s" . undo-tree-save-history)
    ("u l" . undo-tree-load-history)
    ;; Debug (Dirvish uses SPC d for its own actions)
    ("d" . hydra-dape/body)
    ;; Devices
    ("o m s" . mounts/rsync-to-mac-mini)
    ("o m m" . mounts--connect-mac-mini)
    ("o a m" . mounts/mount-android)
    ("o a u" . mounts/unmount-android)
    ;; Workspaces and mail
    ("W" . hydra-workspaces/body)
    ("'" . mu4e))
  "Leader bindings keyed by key strings relative to SPC.")

(defconst leader/group-labels
  '(("b" . "buffers") ("f" . "files") ("p" . "projects") ("t" . "tasks")
    ("s" . "search") ("g" . "goto") ("g E" . "compilation errors")
    ("c" . "code") ("C" . "compilation") ("M" . "multiple cursors")
    ("h" . "help") ("j" . "jujutsu") ("O" . "org") ("u" . "undo history")
    ("o" . "devices") ("o m" . "mac mini") ("o a" . "android")
    ("r" . "registers"))
  "Which-key labels for the leader groups.")

(defvar leader/local-spc-maps nil
  "Alist of (KEYMAP . SPC-PREFIX) for keys a mode adds under SPC.")

(defun leader/local-spc-map (keymap)
  "Return KEYMAP's SPC prefix in Evil Normal state, creating it once.
The prefix replaces SPC in the mode's auxiliary map, so a mode-map binding
of SPC cannot block SPC prefixes.  Keys missing from the prefix fall through
to the shared leader in `leader/map'."
  (or (cdr (assq keymap leader/local-spc-maps))
      (let ((spc (make-sparse-keymap)))
        (push (cons keymap spc) leader/local-spc-maps)
        (evil-define-key* 'normal keymap (kbd "SPC") spc)
        spc)))

(defun leader/define-local (keymap bindings)
  "Bind BINDINGS, (KEY . COMMAND) pairs, under SPC , in KEYMAP's buffers."
  (let ((spc (leader/local-spc-map keymap)))
    (dolist (binding bindings)
      (define-key spc (kbd (concat ", " (car binding))) (cdr binding)))))

(defvar leader/c-prefix-conflicts nil
  "Mode C-c bindings that could not move under SPC , (keys and descriptions).")

(defun leader/c-prefix-bindings (keymap)
  "Return (KEYS . COMMAND) for each binding under KEYMAP's C-c prefix.
KEYS are relative to C-c."
  (let ((cc (lookup-key keymap (kbd "C-c"))) acc)
    (when (keymapp cc)
      (cl-labels ((walk (map prefix)
                    (map-keymap
                     (lambda (event def)
                       (let ((keys (vconcat prefix (vector event))))
                         (if (keymapp def)
                             (walk def keys)
                           (push (cons keys def) acc))))
                     map)))
        (walk cc [])))
    acc))

(defun leader/move-c-prefix (keymap)
  "Move KEYMAP's C-c bindings under SPC , so that C-c copies in its buffers.
A C-c command whose key already names a shared SPC , command is parked on the
Ctrl form of that key (for example C-- for -), and listed in
`leader/c-prefix-conflicts' for review."
  (let ((spc (leader/local-spc-map keymap)))
    (dolist (entry (leader/c-prefix-bindings keymap))
      (let* ((keys (car entry))
             (command (cdr entry))
             (key (vconcat [?\,] keys))
             (existing (lookup-key spc key)))
        (cond
         ((and existing (not (numberp existing)) (not (keymapp existing)))
          (push (list (key-description keys) command existing)
                leader/c-prefix-conflicts)
          (when (and (= (length keys) 1)
                     (not (lookup-key spc (vconcat [?\,] (kbd (concat "C-" (key-description keys)))))))
            (define-key spc (vconcat [?\,] (kbd (concat "C-" (key-description keys)))) command)))
         (t
          (condition-case err
              (define-key spc key command)
            (error (push (list (key-description keys) command (error-message-string err))
                         leader/c-prefix-conflicts)))))))
    (define-key keymap (kbd "C-c") nil)))

(defun leader/search-start ()
  "Start the search that fits the current buffer."
  (interactive)
  (cond ((derived-mode-p 'nov-mode) (call-interactively #'reading/search-book))
        ((derived-mode-p 'emureader-mode) (call-interactively #'pdf/search-new))
        ((or (derived-mode-p 'dired-mode) (bound-and-true-p dirvish-mode))
         (call-interactively #'dirvish-fd))
        (t (call-interactively #'consult-line))))

(dolist (binding leader/bindings)
  (define-key leader/map (kbd (car binding)) (cdr binding)))

(with-eval-after-load 'evil
  (dolist (state '(normal visual motion))
    (evil-global-set-key state (kbd "SPC") leader/map)))

(with-eval-after-load 'which-key
  (apply #'which-key-add-keymap-based-replacements leader/map
         (apply #'append
                (mapcar (lambda (label) (list (car label) (cdr label)))
                        leader/group-labels))))

(with-eval-after-load 'projectile
  (define-key projectile-command-map (kbd "e") 'envrc-command-map))

(provide 'leader)

;;; leader.el ends here

(defun org/roam-menu ()
  "Open the org-roam menu.  org-roam loads on the first press, not at startup."
  (interactive)
  (require 'org-roam)
  (call-interactively 'hydra-org-roam/body))

(defun org/citar-menu ()
  "Open the citar menu.  citar loads on the first press, not at startup."
  (interactive)
  (require 'citar)
  (call-interactively 'hydra-citar/body))

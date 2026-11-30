;;; dirvish.el --- Dirvish file manager and desktop integration -*- lexical-binding: t; -*-

(require 'seq)
(require 'subr-x)
(require 'packages)

(declare-function dired-get-marked-files "dired" (&optional localp arg filter
                                                   distinguish-one-marked error))
(declare-function task-dashboard "task-dashboard" ())
(declare-function task-dashboard-track-process "task-dashboard"
                  (process &rest arguments))
(declare-function task-dashboard-task-process "task-dashboard" (task))
(declare-function dirvish-yank-default-handler "dirvish-yank" (method srcs dest))
(declare-function mounts/cancel-background-operation "mounts" ())
(declare-function mounts/mount-android "mounts" ())
(declare-function mounts/rsync-to-mac-mini "mounts" (&optional destination))
(declare-function mounts/unmount-android "mounts" ())
(declare-function mounts/visit-place "mounts" (path))

(defvar mounts/android-mount-directory)
(defvar mounts/mac-mini-mount-directory)

(packages/declare 'dirvish)

(defgroup file-desktop nil
  "Desktop file integration commands."
  :group 'files)
(defcustom dirvish/drag-command '("ripdrag" "-x")
  "Drag-source command and arguments, followed by the marked files."
  :type '(repeat string) :group 'file-desktop)
(defcustom dirvish/file-manager-command '("thunar")
  "Desktop file manager command, followed by the marked files."
  :type '(repeat string) :group 'file-desktop)
(defcustom dirvish/task-tracking t
  "Track processes started by public Dirvish yank/rsync commands."
  :type 'boolean :group 'file-desktop
  :set (lambda (symbol value)
         (set-default symbol value)
         (when (fboundp 'dirvish/configure-task-tracking)
           (dirvish/configure-task-tracking))))
(defcustom dirvish/selected-window-redisplay-only t
  "Limit the Dirvish redisplay hook to the selected window.
This preserves the existing multi-window workaround; nil uses upstream
redisplay behavior without restricting which window triggers it."
  :type 'boolean :group 'file-desktop)

(defun dirvish/desktop-action (command)
  "Launch desktop COMMAND with marked local files as separate arguments."
  (unless (and (consp command) (seq-every-p #'stringp command))
    (user-error "Desktop command must be a non-empty list of strings"))
  (let ((program (or (executable-find (car command))
                     (user-error "Desktop executable is not installed: %s"
                                 (car command)))))
    (apply #'start-process (car command) nil program
           (append (cdr command) (dirvish--local-files)))))

(when-let* ((dirvish-library (locate-library "dirvish"))
            (extensions-directory
             (expand-file-name "extensions/"
                               (file-name-directory dirvish-library)))
            ((file-directory-p extensions-directory)))
  (add-to-list 'load-path extensions-directory))

(defun dirvish--local-files ()
  "Return marked local Dired files, or signal for remote files."
  (let ((files (dired-get-marked-files)))
    (when (seq-some #'file-remote-p files)
      (user-error "This action only supports local files"))
    (mapcar #'file-local-name files)))

(defun dirvish/drag-files ()
  "Launch the configured drag source with marked local files."
  (interactive)
  (dirvish/desktop-action dirvish/drag-command))

(defun dirvish/open-in-file-manager ()
  "Open marked local files in the configured desktop file manager."
  (interactive)
  (dirvish/desktop-action dirvish/file-manager-command))

;; Preserve existing launcher callers while using a neutral command name.
(defalias 'dirvish/open-in-thunar #'dirvish/open-in-file-manager)

(defun dirvish/command-line (_switch)
  "Handle the `--dirvish' command-line switch."
  (let ((path (when (and command-line-args-left
                         (not (string-prefix-p "-"
                                               (car command-line-args-left))))
                (pop command-line-args-left))))
    (dirvish (or path (expand-file-name "~/")))))

(add-to-list 'command-switch-alist '("--dirvish" . dirvish/command-line))

(defun dirvish--yank-progress (task)
  "Return the percentage reported by a Dirvish yank TASK."
  (when-let* ((process (task-dashboard-task-process task))
              (buffer (process-buffer process))
              ((buffer-live-p buffer)))
    (with-current-buffer buffer
      (let ((progress (dirvish-prop :yank-percent)))
        (when progress
          (if (numberp progress)
              progress
            (string-to-number (format "%s" progress))))))))

(defun dirvish--track-new-processes (before label directory)
  "Track new Dirvish processes absent from BEFORE, with LABEL/DIRECTORY."
  (require 'task-dashboard)
  (dolist (process (process-list))
    (when (and (not (memq process before))
               (eq (process-filter process) #'dirvish-yank-proc-filter))
      (condition-case error
          (task-dashboard-track-process
           process :label label :directory directory
           :progress-function #'dirvish--yank-progress)
        (error
         (message "Could not track Dirvish task: %s" (error-message-string error)))))))

(defun dirvish/track-yank (original method sources destination)
  "Observe public yank handler ORIGINAL for METHOD/SOURCES/DESTINATION."
  (let ((before (process-list)) (directory default-directory))
    (prog1 (funcall original method sources destination)
      (dirvish--track-new-processes
       before (format "Dirvish %s (%d files)" method (length sources)) directory))))

(defun dirvish/track-rsync (original &rest arguments)
  "Observe processes started by the public rsync command ORIGINAL."
  (let ((before (process-list)) (directory default-directory))
    (prog1 (apply original arguments)
      (dirvish--track-new-processes before "Dirvish rsync" directory))))

(defun dirvish/configure-task-tracking ()
  "Apply optional task observers using public command entry points."
  (dolist (entry '((dirvish-yank dirvish-yank-default-handler dirvish/track-yank)
                   (dirvish-rsync dirvish-rsync dirvish/track-rsync)))
    (when (featurep (nth 0 entry))
      (advice-remove (nth 1 entry) (nth 2 entry))
      (when dirvish/task-tracking
        (advice-add (nth 1 entry) :around (nth 2 entry))))))

(defun dirvish/list-tasks ()
  "Show the task dashboard in a bottom pane beside the Dirvish session."
  (interactive)
  (require 'task-dashboard)
  (let ((display-buffer-alist
         '(("\\*Task Dashboard\\*"
            (display-buffer-in-side-window)
            (side . bottom)
            (slot . 0)
            (window-height . 0.30)))))
    (task-dashboard)))

(defun dirvish--pre-redisplay-selected-window (orig window)
  "Run Dirvish's redisplay handler only for the selected WINDOW."
  (when (or (not dirvish/selected-window-redisplay-only)
            (eq (frame-selected-window) window))
    (funcall orig window)))

(use-package dirvish
  :ensure nil
  :demand t
  :custom
  (dirvish-attributes '(file-time))
  (dirvish-cache-dir (cache/folder "dirvish"))
  (dirvish-default-layout '(0 0.0 0.55))
  (dirvish-large-directory-threshold 20000)
  (dirvish-input-debounce 0.03)
  (dirvish-input-throttle 0.15)
  (dirvish-preview-large-file-threshold (* 512 1024))
  (dirvish-preview-buffers-max-count 3)
  (dirvish-mode-line-format
   '(:left (sort symlink) :right (omit yank index)))
  :config
  (dirvish-override-dired-mode)
  (unless (advice-member-p #'dirvish--pre-redisplay-selected-window
                           'dirvish-pre-redisplay-h)
    (advice-add 'dirvish-pre-redisplay-h
                :around #'dirvish--pre-redisplay-selected-window))
  )

(use-package dirvish-history
  :ensure nil
  :commands (dirvish-history-go-backward
             dirvish-history-go-forward
             dirvish-history-menu))

(use-package dirvish-emerge
  :ensure nil
  :commands dirvish-emerge-menu)

(use-package dirvish-extras
  :ensure nil
  :commands dirvish-dispatch
  :bind (:map dirvish-mode-map ("?" . dirvish-dispatch)))

(use-package dirvish-fd
  :ensure nil
  :commands dirvish-fd
  :bind (:map dirvish-mode-map ("/" . dirvish-fd)))

(use-package dirvish-ls
  :ensure nil
  :commands (dirvish-ls-switches-menu dirvish-quicksort)
  :bind (:map dirvish-mode-map ("s" . dirvish-quicksort)))

(use-package dirvish-narrow
  :ensure nil
  :commands dirvish-narrow
  :bind (:map dirvish-mode-map ("N" . dirvish-narrow)))

(use-package dirvish-quick-access
  :ensure nil
  :demand t
  :custom
  (dirvish-quick-access-function #'mounts/visit-place)
  (dirvish-quick-access-entries
   `(("h" "~/" "Home")
     ("d" ,locations/desktop-directory "Desktop")
     ("e" ,user-emacs-directory "Emacs config")
     ("g" ,locations/projects-directory "Git repositories")
     ("m" ,mounts/mac-mini-mount-directory "mac-mini (SMB)")
     ("a" ,mounts/android-mount-directory "Android phone")))
  :bind (:map dirvish-mode-map ("o" . dirvish-quick-access)))

(use-package dirvish-rsync
  :ensure nil
  :commands (dirvish-rsync dirvish-rsync-switches-menu)
  :custom
  (dirvish-rsync-args
   '("--archive"
     "--human-readable"
     "--partial"
     "--partial-dir=.rsync-partial"
     "--info=progress2"
     "--timeout=600")))

(use-package dirvish-subtree
  :ensure nil
  :commands (dirvish-subtree-menu dirvish-subtree-toggle)
  :bind (:map dirvish-mode-map ("TAB" . dirvish-subtree-toggle)))

(use-package dirvish-vc
  :ensure nil
  :commands dirvish-vc-menu)

(use-package dirvish-yank
  :ensure nil
  :commands dirvish-yank-menu
  :bind (:map dirvish-mode-map ("y" . dirvish-yank-menu)))

;; Dirvish keeps its own actions under SPC d and its listing keys in Normal
;; state.  Vim j and k move rows; SPC g j jumps to a named file.  Search from
;; SPC s s is file search here, so the old / key is no longer bound.
(with-eval-after-load 'evil
  (dolist (binding '(("o" . dirvish-quick-access)
                     ("s" . dirvish-quicksort)
                     ("y" . dirvish-yank-menu)
                     ("N" . dirvish-narrow)
                     ("?" . dirvish-dispatch)
                     ("TAB" . dirvish-subtree-toggle)
                     ("j" . evil-next-line)
                     ("k" . evil-previous-line)
                     ("/" . undefined)
                     ;; Vim jump keys for history (plan decision 5, Q5): C-o back, C-i forward.
                     ("C-o" . dirvish-history-go-backward)
                     ("C-i" . dirvish-history-go-forward)))
    (evil-define-key* 'normal dirvish-mode-map (kbd (car binding)) (cdr binding)))
  (let ((spc (leader/local-spc-map dirvish-mode-map)))
    (define-key spc (kbd "d d") #'dirvish/drag-files)
    (define-key spc (kbd "d f") #'dirvish/open-in-file-manager)
    (define-key spc (kbd "d h") #'dired-do-kill-lines)
    (define-key spc (kbd "g j") #'dired-goto-file)))

(with-eval-after-load 'dirvish-yank
  (dirvish/configure-task-tracking))
(with-eval-after-load 'dirvish-rsync
  (dirvish/configure-task-tracking))

;; Keep PostScript documents useful after routing them through Emacs.
(use-package doc-view
  :ensure nil
  :mode (("\\.e?ps\\'" . doc-view-mode-maybe)))

;;; dirvish.el ends here

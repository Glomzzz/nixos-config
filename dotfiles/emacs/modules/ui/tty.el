;;; tty.el --- Terminal display and clipboard integration -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'packages)

(packages/declare 'xclip)
(use-package xclip
  :ensure nil
  :commands xclip-mode)

(defun tty/wayland-clipboard-p ()
  "Non-nil when wl-clipboard can reach this session's Wayland clipboard."
  (and (getenv "WAYLAND_DISPLAY")
       (executable-find "wl-copy")
       (executable-find "wl-paste")))

(defun tty/local-clipboard-p ()
  "Non-nil when a local clipboard tool can reach this terminal's desktop."
  (or (tty/wayland-clipboard-p)
      (and (getenv "DISPLAY")
           (or (executable-find "xclip") (executable-find "xsel")))
      (and (eq system-type 'darwin)
           (executable-find "pbcopy") (executable-find "pbpaste"))))

(defun tty/osc52-copy (text)
  "Send TEXT to the clipboard of the terminal the user is sitting at.
An OSC 52 escape carries the text through SSH to the local terminal, which
stores it (kitty allows this by default: clipboard_control write-clipboard)."
  (send-string-to-terminal
   (concat "\e]52;c;"
           (base64-encode-string (encode-coding-string text 'utf-8) t)
           "\a")))

(defun tty/enable-clipboard ()
  "Use a local desktop clipboard backend when one is available.
Prefer native Wayland over XWayland on a Wayland desktop.  Without a local
clipboard tool, as in an SSH session, copies go out as OSC 52 escapes.
Xclip's selection methods are TTY-specific, leaving GUI frames alone."
  (if (tty/local-clipboard-p)
      (let ((wayland (tty/wayland-clipboard-p)))
        (require 'xclip)
        (when (and wayland (not (get 'xclip-method 'saved-value)))
          (setq xclip-method 'wl-copy
                xclip-program (executable-find "wl-copy")))
        (xclip-mode 1))
    (setq interprogram-cut-function #'tty/osc52-copy)))

;; PGTK's GDK selection code keeps a local copy of selections it owns and
;; relies on SelectionClear to drop it.  On Wayland GDK does not deliver that
;; notification, so once Emacs publishes text it keeps returning its own stale
;; value and stops writing to the compositor clipboard.  Route PGTK clipboard
;; text through wl-clipboard instead; other backends keep Emacs's native
;; handling.

(defconst tty/wayland-text-targets
  '(UTF8_STRING COMPOUND_TEXT STRING TEXT text/plain text/plain\;charset=utf-8)
  "Selection target types served as plain text through wl-clipboard.")

(defun tty/wayland-clipboard-args (selection)
  "Return wl-clipboard arguments selecting SELECTION."
  (if (eq selection 'PRIMARY) '("-p") nil))

(defun tty/wayland-selection-string (value)
  "Return VALUE as text for wl-copy, or nil when unsupported."
  (cond
   ((null value) nil)
   ((stringp value) value)
   ((symbolp value) (symbol-name value))
   ((integerp value) (number-to-string value))
   ((and (consp value)
         (markerp (car value))
         (markerp (cdr value))
         (marker-buffer (car value))
         (eq (marker-buffer (car value)) (marker-buffer (cdr value))))
    (with-current-buffer (marker-buffer (car value))
      (buffer-substring-no-properties
       (marker-position (car value))
       (marker-position (cdr value)))))
   ((and (overlayp value) (overlay-buffer value))
    (with-current-buffer (overlay-buffer value)
      (buffer-substring-no-properties
       (overlay-start value)
       (overlay-end value))))
   ((bufferp value)
    (with-current-buffer value
      (when (mark t)
        (buffer-substring-no-properties
         (min (mark t) (point))
         (max (mark t) (point))))))))

(defun tty/wayland-clipboard-set (selection text)
  "Copy TEXT to Wayland SELECTION with wl-copy.
A nil TEXT clears SELECTION.  Return TEXT."
  (let ((program (executable-find "wl-copy"))
        (args (tty/wayland-clipboard-args selection))
        (coding-system-for-write 'utf-8-unix))
    (when program
      (if (null text)
          (apply #'call-process program nil nil nil
                 (append args '("--clear")))
        (with-temp-buffer
          (insert text)
          (apply #'call-process-region
                 (point-min) (point-max) program nil nil nil args)))))
  text)

(defun tty/wayland-clipboard-get (selection)
  "Return text from Wayland SELECTION with wl-paste, or nil."
  (let ((program (executable-find "wl-paste"))
        (args (append (tty/wayland-clipboard-args selection) '("-n")))
        (coding-system-for-read 'utf-8-unix))
    (when program
      (with-temp-buffer
        (when (eq 0 (apply #'call-process program nil t nil args))
          (buffer-string))))))

(cl-defmethod gui-backend-set-selection
    ((selection (eql 'CLIPBOARD)) value
     &context (window-system pgtk))
  (let ((text (tty/wayland-selection-string value)))
    (if (and (tty/wayland-clipboard-p)
             (or (null value) text))
        (progn
          (tty/wayland-clipboard-set selection text)
          value)
      (cl-call-next-method))))

(cl-defmethod gui-backend-set-selection
    ((selection (eql 'PRIMARY)) value
     &context (window-system pgtk))
  (let ((text (tty/wayland-selection-string value)))
    (if (and (tty/wayland-clipboard-p)
             (or (null value) text))
        (progn
          (tty/wayland-clipboard-set selection text)
          value)
      (cl-call-next-method))))

(cl-defmethod gui-backend-get-selection
    ((selection-symbol (eql 'CLIPBOARD)) target-type
     &context (window-system pgtk))
  (if (and (tty/wayland-clipboard-p)
           (memq target-type tty/wayland-text-targets))
      (tty/wayland-clipboard-get selection-symbol)
    (cl-call-next-method)))

(cl-defmethod gui-backend-get-selection
    ((selection-symbol (eql 'PRIMARY)) target-type
     &context (window-system pgtk))
  (if (and (tty/wayland-clipboard-p)
           (memq target-type tty/wayland-text-targets))
      (tty/wayland-clipboard-get selection-symbol)
    (cl-call-next-method)))

(defun tty/setup ()
  "Enable mouse, tooltips, Unicode borders, and clipboard for a TTY.
Keyboard protocol negotiation is owned by the existing KKP declaration.
Corfu uses Emacs 31's native TTY child frames without corfu-terminal."
  (unless (display-graphic-p)
    (xterm-mouse-mode 1)
    (when (featurep 'tty-child-frames)
      (standard-display-unicode-special-glyphs)
      (tty-tip-mode 1))
    (tty/enable-clipboard)))

(add-hook 'tty-setup-hook #'tty/setup)

;; Handle an ordinary -nw startup too, not just future daemon clients.
(unless (or noninteractive (daemonp) (display-graphic-p))
  (tty/setup))

;; Graphics are intentionally opt-in: the package installs redisplay hooks and
;; advice on several image/document modes. Pin the tested release, never load
;; it during ordinary startup, and do not automatically enable it for clients.
(packages/declare-vc
 'kitty-graphics
 '(:url "https://github.com/cashmeredev/kitty-graphics.el"
   :branch "v1.4.0"
   :vc-backend Git))
(use-package kitty-graphics
  :ensure nil
  :commands (kitty-graphics-mode kitty-graphics-doctor
             kitty-graphics-org-heading-sizes kitty-graphics-typst-preview)
  :custom
  (kitty-graphics-shr-scale 'fit)
  (kitty-graphics-heading-sizes-auto nil)
  (kitty-graphics-enable-video nil)
  (kitty-graphics-enable-browser nil))

(defun tty/describe ()
  "Describe terminal Emacs capabilities without probing or enabling graphics."
  (interactive)
  (let ((frame (selected-frame)))
    (with-help-window "*Terminal Emacs*"
      (princ (format "Terminal: %s\nTERM: %s\nColors: %s\n"
                     (terminal-name frame) (getenv "TERM" frame)
                     (display-color-cells frame)))
      (princ (format "Native TTY child frames: %s\nMouse mode: %s\n"
                     (featurep 'tty-child-frames)
                     (bound-and-true-p xterm-mouse-mode)))
      (princ (format "Clipboard backend: %s\nOptional graphics enabled: %s\n\n"
                     (if (bound-and-true-p xclip-mode) xclip-method 'terminal)
                     (bound-and-true-p kitty-graphics-mode)))
      (princ "Fonts and font size are controlled by the terminal, not Emacs.\n")
      (princ "Use SPC SPC kkp-status to check keyboard protocol negotiation.\n")
      (princ "Use SPC SPC eldoc-doc-buffer for full documentation in a window.\n")
      (princ "Use SPC SPC kitty-graphics-mode to toggle optional image/PDF support,\n")
      (princ "then SPC SPC kitty-graphics-doctor to inspect its terminal support.\n"))))

(provide 'tty)
;;; tty.el ends here

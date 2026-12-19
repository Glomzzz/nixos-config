;;; markdown.el --- Markdown language support -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'packages)
(require 'treesit)

(declare-function markdown-export-file-name "markdown-mode" (&optional extension))
(declare-function markdown-export "markdown-mode" (&optional output-file))
(declare-function markdown-export-and-preview "markdown-mode" ())
(declare-function markdown-live-preview-get-filename "markdown-mode" ())
(defvar markdown-code-lang-modes)

;; markdown-mode provides the editing mode and the preview commands:
;; `markdown-live-preview-mode' (C-c C-c l) renders the buffer in an Emacs
;; window, and `markdown-export-and-preview' (C-c C-c v) opens the exported
;; HTML in the browser.  Emacs also ships `markdown-ts-mode', but it derives
;; from text-mode and would drop these commands, so markdown is deliberately
;; not registered with treesit-auto.
(packages/declare 'markdown-mode)
(use-package markdown-mode
  :ensure nil
  :mode (("\\.md\\'" . markdown-mode)
         ("\\.markdown\\'" . markdown-mode)
         ("\\.mdx\\'" . markdown-mode)
         ("README\\(?:\\.md\\)?\\'" . gfm-mode))
  :after hydra
  ;; The menu lives in the mode map, so it only runs in Markdown buffers.
  ;; Menu adapted from the hydra wiki's markdown-mode example.
  :hydra (hydra-markdown
          (:hint nil)
          "
Format: _s_ bold  _e_ italic  _c_ code  _b_ blockquote  _p_ pre
Heading: _h_ auto  _1_ h1  _2_ h2  _3_ h3  _4_ h4
Lists: _m_ item  _l_ promote  _r_ demote  _u_ move up  _d_ move down
Links: _L_ link  _U_ uri  _F_ footnote  _W_ wiki link  _R_ reference  _q_ quit"
          ("s" markdown-insert-bold)
          ("e" markdown-insert-italic)
          ("b" markdown-insert-blockquote :color blue)
          ("p" markdown-insert-pre :color blue)
          ("c" markdown-insert-code)
          ("h" markdown-insert-header-dwim)
          ("1" markdown-insert-header-atx-1)
          ("2" markdown-insert-header-atx-2)
          ("3" markdown-insert-header-atx-3)
          ("4" markdown-insert-header-atx-4)
          ("m" markdown-insert-list-item)
          ("l" markdown-promote)
          ("r" markdown-demote)
          ("d" markdown-move-down)
          ("u" markdown-move-up)
          ("L" markdown-insert-link :color blue)
          ("U" markdown-insert-uri :color blue)
          ("F" markdown-insert-footnote :color blue)
          ("W" markdown-insert-wiki-link :color blue)
          ("R" markdown-insert-reference-link :color blue)
          ("q" nil :color blue))
  :custom
  ;; pandoc converts on stdin/stdout; gfm matches GitHub-flavored Markdown.
  (markdown-command '("pandoc" "--from=gfm" "--to=html5" "--standalone"))
  (markdown-fontify-code-blocks-natively t))

;;; Code block fontification

;; markdown-mode's built-in native fontification starts a fresh temporary
;; buffer and major mode for every block on every refontification.  Keep
;; markdown-mode's block detection and faces, but reuse a Tree-sitter parser
;; and cache face ranges by block content.  Conventional modes remain the
;; fallback, also cached by content.

(defconst markdown--code-fontify-cache-limit 512
  "Maximum number of cached code block fontification results per buffer.")

(defvar-local markdown--code-fontify-cache nil
  "Per-buffer cache of code block faces keyed by mode and content hash.")

(defvar markdown--treesit-config-cache (make-hash-table :test #'eq)
  "Harvested Tree-sitter font-lock configuration for code block modes.")

(defvar markdown--treesit-work-buffers (make-hash-table :test #'eq)
  "Reusable hidden buffers holding code block parsers by major mode.")

(defconst markdown--code-mode-fallbacks
  '((nix-ts-mode . nix-mode)
    (rust-ts-mode . rust-mode)
    (js-ts-mode . js-mode)
    (typescript-ts-mode . typescript-mode)
    (tsx-ts-mode . typescript-tsx-mode)
    (c-ts-mode . c-mode)
    (c++-ts-mode . c++-mode)
    (typst-ts-mode . typst-mode)
    (nushell-ts-mode . nushell-mode))
  "Conventional fallback modes for Tree-sitter code block modes.")

(defun markdown--code-fontify-cache ()
  "Return the current buffer's code block fontification cache."
  (or markdown--code-fontify-cache
      (setq markdown--code-fontify-cache
            (make-hash-table :test #'equal))))

(defun markdown--code-mode-candidates (lang)
  "Return candidate major modes for fenced code block language LANG."
  (when (and (stringp lang) (not (string= lang "")))
    (let* ((name (downcase lang))
           (mapped (or (cdr (assoc lang markdown-code-lang-modes))
                       (cdr (assoc name markdown-code-lang-modes))))
           (candidates
            (list mapped
                  (intern (concat name "-ts-mode"))
                  (intern (concat name "-mode"))))
           (fallback
            (when mapped
              (or (cdr (assq mapped markdown--code-mode-fallbacks))
                  (let ((mapped-name (symbol-name mapped)))
                    (when (string-suffix-p "-ts-mode" mapped-name)
                      (intern
                       (concat (substring
                                mapped-name 0
                                (- (length mapped-name)
                                   (length "-ts-mode")))
                               "-mode"))))))))
      (when fallback
        (setq candidates (append candidates (list fallback))))
      (delete-dups (delq nil candidates)))))

(defun markdown--code-mode-usable-p (mode)
  "Return non-nil if MODE can safely fontify a Markdown code block."
  (and (symbolp mode)
       (fboundp mode)
       (not (memq mode '(markdown-mode gfm-mode markdown-ts-mode
                         markdown-view-mode)))
       (not (and (fboundp 'provided-mode-derived-p)
                 (provided-mode-derived-p mode 'markdown-mode)))))

(defun markdown--treesit-mode-p (mode)
  "Return non-nil when MODE is a Tree-sitter major mode."
  (string-suffix-p "-ts-mode" (symbol-name mode)))

(defun markdown--harvest-treesit-config (mode)
  "Return Tree-sitter font-lock configuration harvested from MODE."
  (condition-case nil
      (with-temp-buffer
        (let ((inhibit-message t)
              (message-log-max nil)
              ;; Harvesting must never prompt to install a missing grammar.
              (treesit-auto-install-grammar nil))
          (delay-mode-hooks (funcall mode))
          (let ((language (treesit-language-at (point-min))))
            (when (and language
                       (treesit-ready-p language t)
                       treesit-font-lock-settings)
              (list :language language
                    :settings treesit-font-lock-settings)))))
    (error nil)))

(defun markdown--treesit-config (mode)
  "Return cached Tree-sitter configuration for MODE, or nil."
  (let ((cached (gethash mode markdown--treesit-config-cache 'missing)))
    (if (not (eq cached 'missing))
        cached
      (let ((config (markdown--harvest-treesit-config mode)))
        (puthash mode config markdown--treesit-config-cache)
        config))))

(defun markdown--treesit-work-buffer (mode config)
  "Return a hidden work buffer for MODE using CONFIG."
  (let ((buffer (gethash mode markdown--treesit-work-buffers)))
    (unless (buffer-live-p buffer)
      (setq buffer (generate-new-buffer
                    (format " *markdown-code-ts:%s*" mode)))
      (puthash mode buffer markdown--treesit-work-buffers)
      (with-current-buffer buffer
        (let ((inhibit-message t))
          (setq-local treesit-font-lock-settings
                      (plist-get config :settings))
          (setq-local treesit-range-settings nil)
          (setq-local treesit-primary-parser
                      (treesit-parser-create
                       (plist-get config :language))))))
    buffer))

(defun markdown--collect-face-ranges (origin)
  "Collect face ranges in the current buffer relative to ORIGIN."
  (let ((pos (point-min))
        ranges)
    (while (< pos (point-max))
      (let ((next (next-single-property-change pos 'face nil (point-max)))
            (face (get-text-property pos 'face)))
        (when face
          (push (list (- pos origin) (- next origin) face) ranges))
        (setq pos next)))
    (nreverse ranges)))

(defun markdown--treesit-collect (mode config start end)
  "Return relative face ranges for MODE over the block START..END."
  (condition-case nil
      (let ((content (buffer-substring-no-properties start end))
            (buffer (markdown--treesit-work-buffer mode config)))
        (with-current-buffer buffer
          (let ((inhibit-message t)
                (message-log-max nil))
            ;; Keep modification hooks enabled so the parser sees the change.
            (erase-buffer)
            (insert content)
            (treesit-font-lock-fontify-region (point-min) (point-max))
            (markdown--collect-face-ranges (point-min)))))
    (error 'unsupported)))

(defun markdown--conventional-collect (mode start end)
  "Return relative face ranges for conventional MODE over START..END."
  (condition-case nil
      (let ((content (buffer-substring-no-properties start end)))
        (with-temp-buffer
          (let ((inhibit-message t)
                (message-log-max nil))
            (insert content)
            (delay-mode-hooks (funcall mode))
            (let ((font-lock-mode t))
              (font-lock-ensure))
            (markdown--collect-face-ranges (point-min)))))
    (error 'unsupported)))

(defun markdown--code-block-faces (mode start end)
  "Return faces for the block START..END using MODE.
Cache by mode and content hash.  Return `unsupported' when the mode
cannot handle the block."
  (let* ((key (cons mode (secure-hash 'sha256 (current-buffer) start end)))
         (cache (markdown--code-fontify-cache))
         (cached (gethash key cache 'missing)))
    (if (not (eq cached 'missing))
        cached
      (let ((faces
             (if (markdown--treesit-mode-p mode)
                 (if-let* ((config (markdown--treesit-config mode)))
                     (markdown--treesit-collect mode config start end)
                   'unsupported)
               (markdown--conventional-collect mode start end))))
        (when (> (hash-table-count cache)
                 markdown--code-fontify-cache-limit)
          (clrhash cache))
        (puthash key faces cache)
        faces))))

(defun markdown/fontify-code-block-natively (lang start end)
  "Fontify code block between START and END for LANG.
Override markdown-mode's per-block temporary-buffer implementation with
cached Tree-sitter settings or a cached conventional-mode fallback."
  (let ((modes (markdown--code-mode-candidates lang))
        faces
        handled)
    (while (and modes (not handled))
      (let ((mode (pop modes)))
        (when (markdown--code-mode-usable-p mode)
          (let ((result (markdown--code-block-faces mode start end)))
            (unless (eq result 'unsupported)
              (setq faces result handled t))))))
    (remove-text-properties start end '(face nil))
    (if handled
        (dolist (range faces)
          (put-text-property (+ start (nth 0 range))
                             (+ start (nth 1 range))
                             'face (nth 2 range)))
      (add-text-properties start end '(face markdown-pre-face)))
    (add-text-properties start end
                         '(font-lock-fontified t fontified t
                           font-lock-multiline t))
    nil))

(defun markdown/configure-code-blocks ()
  "Install code block language mappings and fontification advice."
  (dolist (entry
           '(("nix" . nix-ts-mode)
             ("rust" . rust-ts-mode)
             ("rs" . rust-ts-mode)
             ("javascript" . js-ts-mode)
             ("js" . js-ts-mode)
             ("typescript" . typescript-ts-mode)
             ("ts" . typescript-ts-mode)
             ("tsx" . tsx-ts-mode)
             ("c" . c-ts-mode)
             ("C" . c-ts-mode)
             ("cpp" . c++-ts-mode)
             ("c++" . c++-ts-mode)
             ("C++" . c++-ts-mode)
             ("cc" . c++-ts-mode)
             ("typst" . typst-ts-mode)
             ("nu" . nushell-ts-mode)
             ("nushell" . nushell-ts-mode)
             ("haskell" . haskell-mode)
             ("hs" . haskell-mode)
             ("elisp" . emacs-lisp-mode)
             ("emacs-lisp" . emacs-lisp-mode)
             ("el" . emacs-lisp-mode)
             ("sh" . sh-mode)
             ("shell" . sh-mode)
             ("bash" . sh-mode)
             ("zsh" . sh-mode)))
    (setf (alist-get (car entry) markdown-code-lang-modes nil nil #'equal)
          (cdr entry)))
  (unless (advice-member-p #'markdown/fontify-code-block-natively
                           #'markdown-fontify-code-block-natively)
    (advice-add 'markdown-fontify-code-block-natively
                :override
                #'markdown/fontify-code-block-natively)))

(with-eval-after-load 'markdown-mode
  (markdown/configure-code-blocks))

(defvar markdown/preview-directory
  (expand-file-name "emacs/markdown-preview/" temporary-file-directory)
  "Directory for markdown preview HTML exports.
Defaults to /tmp/emacs/markdown-preview/ through
`temporary-file-directory'.")

(defun markdown/preview-file ()
  "Return the preview-directory HTML path for the current buffer.
The name keeps the source base name plus a hash of the source path so
files that share a base name cannot collide.  Returns nil when the
buffer does not visit a file."
  (when-let* ((file (markdown-export-file-name ".html")))
    (let ((dir (file-name-as-directory markdown/preview-directory)))
      (make-directory dir t)
      (expand-file-name
       (concat (file-name-base file)
               "-" (substring (sha1 file) 0 8) ".html")
       dir))))

(defun markdown/live-preview-filename (_orig)
  "Redirect live-preview exports to `markdown/preview-directory'."
  (markdown/preview-file))

(defun markdown/export-and-preview (_orig)
  "Export to `markdown/preview-directory' and browse the result."
  (if-let* ((file (markdown/preview-file)))
      (browse-url-of-file (markdown-export file))
    (user-error "Buffer %s does not visit a file" (current-buffer))))

;; markdown-mode writes preview HTML next to the source file by default;
;; keep the project tree clean instead.  `markdown-preview' (C-c C-c p)
;; already renders from a temporary file, so only the live preview and the
;; export-and-preview commands need the redirect.
(with-eval-after-load 'markdown-mode
  (unless (advice-member-p #'markdown/live-preview-filename
                           #'markdown-live-preview-get-filename)
    (advice-add 'markdown-live-preview-get-filename
                :around
                #'markdown/live-preview-filename))
  (unless (advice-member-p #'markdown/export-and-preview
                           #'markdown-export-and-preview)
    (advice-add 'markdown-export-and-preview
                :around
                #'markdown/export-and-preview)))

;; Markdown shares the document keys under SPC , with Org; the rest are
;; Markdown-only, and previews are grouped under SPC C.
(with-eval-after-load 'markdown-mode
  (leader/define-local markdown-mode-map
    '(("b" . markdown-insert-bold)
      ("i" . markdown-insert-italic)
      ("c" . markdown-insert-code)
      ("h" . markdown-insert-header-dwim)
      ("1" . markdown-insert-header-atx-1)
      ("2" . markdown-insert-header-atx-2)
      ("3" . markdown-insert-header-atx-3)
      ("4" . markdown-insert-header-atx-4)
      ("m" . markdown-insert-list-item)
      ("l" . markdown-insert-link)
      ("f" . markdown-insert-footnote)
      ("q" . markdown-insert-blockquote)
      ("P" . markdown-insert-pre)
      ("<" . markdown-promote)
      (">" . markdown-demote)
      ("K" . markdown-move-up)
      ("J" . markdown-move-down)
      ("U" . markdown-insert-uri)
      ("W" . markdown-insert-wiki-link)
      ("R" . markdown-insert-reference-link-dwim)))
  (let ((spc (leader/local-spc-map markdown-mode-map)))
    (define-key spc (kbd "C v") #'markdown-live-preview-mode)
    (define-key spc (kbd "C V") #'markdown-preview)
    (define-key spc (kbd "C E") #'markdown-export-and-preview)))

;; Markdown's own C-c prefix moves under SPC , so C-c copies here too.
(with-eval-after-load 'markdown-mode
  (leader/move-c-prefix markdown-mode-map))

;;; markdown.el ends here

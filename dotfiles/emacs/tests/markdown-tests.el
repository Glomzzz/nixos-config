;;; markdown-tests.el --- Markdown code block fontification regressions -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(defmacro markdown-test/with-buffer (text &rest body)
  "Fontify TEXT in a temporary markdown-mode buffer, then run BODY."
  (declare (indent 1) (debug t))
  `(let ((buffer (generate-new-buffer "markdown-code-test")))
     (unwind-protect
         (with-current-buffer buffer
           (insert ,text)
           (let ((noninteractive nil)
                 (enable-local-variables nil)
                 (enable-dir-local-variables nil))
             (markdown-mode)
             (font-lock-mode 1)
             (font-lock-ensure))
           ,@body)
       (when (buffer-live-p buffer)
         (with-current-buffer buffer (set-buffer-modified-p nil))
         (kill-buffer buffer)))))

(defun markdown-test/token-faces (token)
  "Return face symbols at the first occurrence of TOKEN in the buffer."
  (goto-char (point-min))
  (should (search-forward token nil t))
  (let ((face (get-text-property (- (point) (length token)) 'face)))
    (if (listp face) face (list face))))

(defun markdown-test/should-have-face (token face)
  "Assert the first occurrence of TOKEN has FACE."
  (should (memq face (markdown-test/token-faces token))))

(ert-deftest config-test/markdown-code-block-uses-tree-sitter-faces ()
  (require 'markdown-mode)
  (let ((ready (treesit-ready-p 'rust t)))
    (when (getenv "EMACS_TEST_REQUIRE_GRAMMARS") (should ready))
    (skip-unless ready)
    (markdown-test/with-buffer
     "# Test

```rust
let rust_value: usize = 42; // rustcomment
```
"
     (markdown-test/should-have-face "let" 'font-lock-keyword-face)
     (markdown-test/should-have-face "rust_value" 'font-lock-variable-name-face)
     (markdown-test/should-have-face "// rustcomment" 'font-lock-comment-face)
     (markdown-test/should-have-face "let" 'markdown-code-face)
     (should (eq (plist-get (markdown--treesit-config 'rust-ts-mode) :language)
                 'rust))
     (should (hash-table-p markdown--code-fontify-cache))
     (should (> (hash-table-count markdown--code-fontify-cache) 0)))))

(ert-deftest config-test/markdown-code-block-conventional-fallback-and-unknown-language ()
  (require 'markdown-mode)
  (markdown-test/with-buffer
   "```elisp
(defun elisp-foo (x) (+ x 1)) ; elispcomment
```

```unknownlang
plain unknown text
```
"
   (markdown-test/should-have-face "defun" 'font-lock-keyword-face)
   (markdown-test/should-have-face "elispcomment" 'font-lock-comment-face)
   (markdown-test/should-have-face "plain unknown text" 'markdown-pre-face)
   (should (advice-member-p #'markdown/fontify-code-block-natively
                            #'markdown-fontify-code-block-natively))))

(ert-deftest config-test/markdown-code-block-language-mapping-and-idempotent-setup ()
  (require 'markdown-mode)
  (let ((before (length markdown-code-lang-modes)))
    (markdown/configure-code-blocks)
    (markdown/configure-code-blocks)
    (should (= (length markdown-code-lang-modes) before)))
  (dolist (entry '(("nix" . nix-ts-mode)
                   ("rs" . rust-ts-mode)
                   ("ts" . typescript-ts-mode)
                   ("cpp" . c++-ts-mode)
                   ("nu" . nushell-ts-mode)
                   ("hs" . haskell-mode)
                   ("bash" . sh-mode)))
    (should (eq (cdr (assoc (car entry) markdown-code-lang-modes))
                (cdr entry))))
  (should (memq 'rust-ts-mode (markdown--code-mode-candidates "rust")))
  (should (memq 'rust-mode (markdown--code-mode-candidates "rust")))
  (should-not (markdown--code-mode-usable-p 'markdown-mode))
  (should-not (markdown--code-mode-usable-p 'gfm-mode))
  (should (advice-member-p #'markdown/fontify-code-block-natively
                           #'markdown-fontify-code-block-natively)))

(ert-deftest config-test/markdown-code-block-missing-grammar-falls-back-without-prompt ()
  (require 'markdown-mode)
  (let ((prompts nil)
        (collected-modes nil)
        (orig (symbol-function 'markdown--conventional-collect))
        (markdown--treesit-config-cache (make-hash-table :test #'eq)))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil))
              ((symbol-function 'y-or-n-p)
               (lambda (prompt) (push prompt prompts) nil))
              ((symbol-function 'markdown--conventional-collect)
               (lambda (mode start end)
                 (push mode collected-modes)
                 (funcall orig mode start end))))
      (let ((treesit-auto-install 'prompt)
            (treesit-auto-install-grammar 'ask))
        (markdown-test/with-buffer
         "```rust
let fallback_value = 1; // fallbackcomment
```
"
         (should-not prompts)
         (should (memq 'rust-mode collected-modes))
         (markdown-test/should-have-face "let" 'font-lock-keyword-face)
         (markdown-test/should-have-face "fallbackcomment" 'font-lock-comment-face))))))

(ert-deftest config-test/markdown-code-block-cache-reuses-unchanged-blocks ()
  (require 'markdown-mode)
  (let* ((orig (symbol-function 'markdown--conventional-collect))
         (calls 0))
    (cl-letf (((symbol-function 'markdown--conventional-collect)
               (lambda (mode start end)
                 (cl-incf calls)
                 (funcall orig mode start end))))
      (markdown-test/with-buffer
       "# Title

prose before

```elisp
(defun cache-foo (x) (+ x 1))
```

prose after
"
       (should (= calls 1))
       (goto-char (point-min))
       (search-forward "prose before")
       (replace-match "prose changed")
       (font-lock-flush)
       (font-lock-ensure)
       (should (= calls 1))
       (goto-char (point-min))
       (search-forward "(+ x 1)")
       (replace-match "(+ x 1) ; newcomment)")
       (font-lock-flush)
       (font-lock-ensure)
       (should (= calls 2))
       (markdown-test/should-have-face "newcomment" 'font-lock-comment-face)
       (should (> (hash-table-count markdown--code-fontify-cache) 0))))))

(ert-deftest config-test/markdown-code-block-tree-sitter-refreshes-on-edit ()
  (require 'markdown-mode)
  (let ((ready (treesit-ready-p 'rust t)))
    (when (getenv "EMACS_TEST_REQUIRE_GRAMMARS") (should ready))
    (skip-unless ready)
    (let* ((orig (symbol-function 'markdown--treesit-collect))
           (calls 0))
      (cl-letf (((symbol-function 'markdown--treesit-collect)
                 (lambda (mode config start end)
                   (cl-incf calls)
                   (funcall orig mode config start end))))
        (markdown-test/with-buffer
         "```rust
let old_value = 1; // oldcomment
```
"
         (should (= calls 1))
         (markdown-test/should-have-face "let" 'font-lock-keyword-face)
         (goto-char (point-min))
         (search-forward "old_value")
         (replace-match "new_value")
         (font-lock-flush)
         (font-lock-ensure)
         (should (= calls 2))
         (markdown-test/should-have-face "new_value" 'font-lock-variable-name-face))))))

;;; markdown-tests.el ends here

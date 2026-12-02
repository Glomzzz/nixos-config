;;; key-inventory-tests.el --- Every keymap has a disposition -*- lexical-binding: t; -*-

;; plans/non-modal-emacs-keys.md, Approach step 1: every loaded keymap has a row in
;; tests/fixtures/key-dispositions.tsv, so no binding is left without a decision.

(require 'ert)
(require 'cl-lib)

(defconst config-test/key-dispositions-file
  (expand-file-name "tests/fixtures/key-dispositions.tsv" user-emacs-directory)
  "Disposition rows: keymap name, rule, and note, one per line.")

(defun config-test/key-disposition-names ()
  "Return the keymap names listed in the disposition fixture."
  (let (names)
    (with-temp-buffer
      (insert-file-contents config-test/key-dispositions-file)
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (buffer-substring (line-beginning-position) (line-end-position))))
          (unless (or (string-empty-p line) (string-prefix-p "#" line))
            (push (car (split-string line "\t")) names)))
        (forward-line 1)))
    names))

(ert-deftest config-test/every-keymap-has-a-disposition ()
  "Every keymap variable the config loads is classified in the disposition fixture."
  (let ((known (config-test/key-disposition-names))
        (missing nil))
    (mapatoms
     (lambda (symbol)
       (when (and (boundp symbol)
                  (keymapp (symbol-value symbol))
                  (not (member (symbol-name symbol) known)))
         (push (symbol-name symbol) missing))))
    (should-not (sort missing #'string<))))

(ert-deftest config-test/disposition-rules-are-known ()
  "Every disposition row uses one of the rules named in the plan."
  (with-temp-buffer
    (insert-file-contents config-test/key-dispositions-file)
    (goto-char (point-min))
    (let ((bad nil))
      (while (not (eobp))
        (let ((line (buffer-substring (line-beginning-position) (line-end-position))))
          (unless (or (string-empty-p line) (string-prefix-p "#" line))
            (let ((rule (cadr (split-string line "\t"))))
              (unless (member rule '("R1" "R2" "R3" "R4" "R5" "R6"))
                (push line bad)))))
        (forward-line 1))
      (should-not bad))))

(provide 'key-inventory-tests)
;;; key-inventory-tests.el ends here

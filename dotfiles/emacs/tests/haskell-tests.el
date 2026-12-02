;;; haskell-tests.el --- Haskell paste formatting -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(ert-deftest config-test/haskell-dedent-removes-the-shared-indent ()
  "Pasted code loses the indentation its lines share and keeps the relative indent."
  (should (equal (haskell/dedent-string "    main = do\n      print 1\n")
                 "main = do\n  print 1\n"))
  (should (equal (haskell/dedent-string "  a\n\n  b") "a\n\nb"))
  (should (equal (haskell/dedent-string "x\n") "x\n")))

(ert-deftest config-test/haskell-format-keeps-text-it-cannot-format ()
  "Without Ormolu, or for a snippet Ormolu rejects, the text comes back unchanged."
  (cl-letf (((symbol-function 'executable-find) (lambda (&rest _) nil)))
    (should (equal (haskell/format-string "  print 1") "  print 1")))
  (skip-unless (executable-find "ormolu"))
  (should (equal (haskell/format-string "print 1 +") "print 1 +")))

(ert-deftest config-test/haskell-paste-is-dedented-and-formatted ()
  "Yanking indented Haskell into a Haskell buffer leaves it flush-left and formatted."
  (skip-unless (executable-find "ormolu"))
  (with-temp-buffer
    (setq major-mode 'haskell-mode)
    (insert-for-yank "    main :: IO ()\n    main = do\n        let xs = [1,2,3]\n            ys = map (+1) xs\n        mapM_ print ys\n")
    (should (equal (buffer-string)
                   "main :: IO ()\nmain = do\n  let xs = [1, 2, 3]\n      ys = map (+ 1) xs\n  mapM_ print ys\n"))))

(ert-deftest config-test/yank-outside-haskell-is-unchanged ()
  "Text yanked into a non-Haskell buffer keeps its indentation."
  (with-temp-buffer
    (setq major-mode 'text-mode)
    (insert-for-yank "    a\n    b\n")
    (should (equal (buffer-string) "    a\n    b\n"))))

(provide 'haskell-tests)
;;; haskell-tests.el ends here

;;; eglot-settings-tests.el --- Eglot connection and logging policy -*- lexical-binding: t; -*-

(require 'ert)
(require 'eglot)

(ert-deftest config-test/eglot-connects-in-background-without-event-log ()
  (should (eql eglot-sync-connect 0))
  (should (eql (plist-get eglot-events-buffer-config :size) 0)))

(provide 'eglot-settings-tests)

;;; eglot-settings-tests.el ends here

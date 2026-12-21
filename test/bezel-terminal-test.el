;;; bezel-terminal-test.el --- Terminal face checks  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'ert)
(require 'bezel-terminal)

(ert-deftest bezel-terminal-indexed-palette ()
  (dolist (dark '(nil t))
    (let ((specs (bezel-terminal--faces dark)) colors)
      (dolist (level '("" "bright-"))
        (dolist (name '(black red green yellow blue magenta cyan white))
          (let* ((face (intern (format "ghostel-color-%s%s" level name)))
                 (color (plist-get (cadr (caadr (assq face specs))) :foreground)))
            (should (string-match-p "\\`#[[:xdigit:]]\\{6\\}\\'" color))
            (push color colors))))
      (should (= 16 (length (delete-dups colors)))))))

(ert-deftest bezel-terminal-inherit-grid-and-preserve-cursor ()
  (dolist (dark '(nil t))
    (let* ((specs (bezel-terminal--faces dark))
           (base (cadr (caadr (assq 'ghostel-default specs)))))
      (should (equal (plist-get base :background) (if dark "#1b1f27" "#fefefe")))
      (should-not (assq 'cursor specs))
      (dolist (entry specs)
        (let ((attrs (cadr (caadr entry))))
          (dolist (key '(:family :font :height :width :box))
            (should-not (plist-member attrs key))))))))

;;; bezel-terminal-test.el ends here

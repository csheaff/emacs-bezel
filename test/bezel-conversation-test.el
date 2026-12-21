;;; bezel-conversation-test.el --- Reader lifecycle tests  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'bezel-clone)
(require 'bezel-conversation)
(defvar bezel-compact-mode)
(defvar roost-reading-mode)

(defun bezel-conversation-test--fill (buffer _key reply)
  "Recreate Roost's major-mode reset and one SHR reply in BUFFER."
  (with-current-buffer buffer
    (let ((inhibit-read-only t))
      (special-mode)
      (erase-buffer)
      (setq-local line-spacing 3 word-wrap nil truncate-lines nil cursor-type 'box
                  display-line-numbers t roost-reading-mode t)
      (bezel-conversation--capture #'insert reply 'reply)
      (set-buffer-modified-p nil)
      'filled)))

(defmacro bezel-conversation-test--reader (&rest body)
  (declare (indent 0))
  `(with-temp-buffer
     (let ((bezel-compact-mode t))
       (cl-letf (((symbol-function 'bezel-chrome--svg-p) (lambda () t))
                 ((symbol-function 'bezel-chrome--image) (lambda (&rest _) '(image))))
         (bezel-conversation--render #'bezel-conversation-test--fill
                                     (current-buffer) 'task "Answer")
         (should (= line-spacing 1))
         (should bezel-conversation--overlays)
         ,@body))))

(ert-deftest bezel-conversation-restore-only-owned-settings ()
  (bezel-conversation-test--reader
    (setq-local line-spacing 6 cursor-type 'hbar)
    (kill-local-variable 'word-wrap)
    (dolist (bezel--appearance '(light dark))
      (bezel-conversation--style)
      (should (= line-spacing 6))
      (should (eq cursor-type 'hbar))
      (should-not (local-variable-p 'word-wrap))
      (should-not display-line-numbers))
    ;; An edit made just before disabling also wins.
    (setq-local truncate-lines t)
    (bezel-conversation--leave)
    (should truncate-lines)
    (should display-line-numbers)
    (should (= line-spacing 6))
    (should (eq cursor-type 'hbar))
    (should-not (local-variable-p 'word-wrap))
    (should-not (buffer-modified-p))
    (should-not (overlays-in (point-min) (point-max)))
    (should-not bezel-conversation--saved)
    (should-not (get-text-property 1 'bezel-conversation-part))
    (should-not (memq #'bezel-conversation--leave change-major-mode-hook))))

(ert-deftest bezel-conversation-refresh-preserves-local-edits ()
  (bezel-conversation-test--reader
    (setq-local line-spacing 5)
    (bezel-conversation--style)
    (setq-local display-line-numbers 'relative)
    (kill-local-variable 'word-wrap)
    (should (eq 'filled
                (bezel-conversation--render #'bezel-conversation-test--fill
                                            (current-buffer) 'task "New answer")))
    (should (equal (buffer-string) "New answer"))
    (should (equal cursor-type '(bar . 2)))
    (should bezel-conversation--overlays)
    (bezel-conversation--style)
    (bezel-conversation--leave)
    (should (eq cursor-type 'box))
    (should (= line-spacing 5))
    (should (eq display-line-numbers 'relative))
    (should-not (local-variable-p 'word-wrap))))

(ert-deftest bezel-conversation-stale-ranges-are-discarded ()
  (bezel-conversation-test--reader
    (bezel-conversation--leave)
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert "New"))
    (bezel-conversation--style)
    (should-not bezel-conversation--ranges)
    (should-not (get-text-property 1 'bezel-conversation-part))
    (should-not bezel-conversation--overlays)
    (should (= line-spacing 3))))

(ert-deftest bezel-conversation-clones-keep-independent-edits ()
  (bezel-conversation-test--reader
    (let ((clone-indirect-buffer-hook (copy-sequence clone-indirect-buffer-hook))
          (clone-buffer-hook (copy-sequence clone-buffer-hook)))
      (unwind-protect
          (progn
            (bezel-clone--install t)
            (dolist (clone '(clone-buffer clone-indirect-buffer))
              (let ((other (funcall clone nil nil)))
                (unwind-protect
                    (with-current-buffer other
                      (setq-local line-spacing 7)
                      (bezel-conversation--style)
                      (bezel-conversation--leave)
                      (should (= line-spacing 7))
                      (should-not (overlays-at 1)))
                  (kill-buffer other)))
              (should (eq (get-text-property 1 'bezel-conversation-part) 'reply))
              (should (overlays-at 1))
              (should (= line-spacing 1))))
        (bezel-clone--install nil)))
    (bezel-conversation--leave)
    (should (= line-spacing 3))
    (should-not (get-text-property 1 'bezel-conversation-part))
    (bezel-conversation--style)
    (should (overlays-at 1))
    (should (= line-spacing 1))))

;;; bezel-conversation-test.el ends here

;;; bezel-desktop-test.el --- Compact desktop tests  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'ert)
(require 'bezel-compact)
(defvar vc-mode)

(ert-deftest bezel-desktop-activity-keeps-task-spacing ()
  (let ((bezel-compact-mode nil)
        (bezel-compact-roomier-tasks nil)
        (bezel-sidebar-show-activity nil)
        redraws)
    (cl-letf (((symbol-function 'bezel-roost--refresh)
               (lambda () (push bezel-sidebar-show-activity redraws))))
      (should-error (bezel-compact-toggle-activity) :type 'user-error)
      (setq bezel-compact-mode t)
      (call-interactively #'bezel-compact-toggle-activity)
      (should bezel-sidebar-show-activity)
      (should-not bezel-compact-roomier-tasks)
      (with-temp-buffer (call-interactively #'bezel-compact-toggle-activity))
      (should-not bezel-sidebar-show-activity)
      (should-not bezel-compact-roomier-tasks)
      (should (equal redraws '(nil t))))))

(ert-deftest bezel-desktop-tab-label-safety ()
  (let ((title "a&b <text> '50%'"))
    (should (equal (bezel-chrome--escape title) "a&amp;b &lt;text&gt; '50%'"))
    ;; Custom tabs and single-target tabs must remain intact.
    (should (equal title (bezel-chrome--tab title)))
    (should (equal "" (bezel-chrome--tab "")))
    (let ((custom (propertize title 'tab (current-buffer) 'display "Custom")))
      (should (equal-including-properties custom (bezel-chrome--tab (copy-sequence custom)))))))

(ert-deftest bezel-desktop-vc-properties ()
  (let ((map (make-sparse-keymap)))
    (cl-letf (((symbol-function 'bezel-chrome--image) (lambda (&rest _) '(image))))
      (dolist (state '(":" "-" "!" "?"))
        (let* ((vc-mode (propertize (concat " Git" state "path/name") 'local-map map 'help-echo "Git"))
               (out (bezel-chrome--vc)))
          (should (equal vc-mode out))
          (should (equal (get-text-property 1 'display out) '(image)))
          (should (eq (not (get-text-property 4 'display out)) (not (member state '(":" "-")))))
          (should-not (get-text-property 5 'display out))
          (should (eq map (get-text-property 1 'local-map out)))
          (should (equal "Git" (get-text-property 6 'help-echo out)))
          (should-not (get-text-property 1 'display vc-mode)))))))

;;; bezel-desktop-test.el ends here

;;; bezel-appearance-test.el --- Session and profile colors -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'ert)
(require 'bezel)
(require 'bezel-settings)

(ert-deftest bezel-appearance-standalone-switch ()
  (let ((bezel-compact-mode t) (bezel--appearance nil)
        (bezel-appearance-function nil) (custom-enabled-themes '(ef-reverie))
        (applied 0))
    (cl-letf (((symbol-function 'bezel-compact--apply) (lambda () (cl-incf applied))))
      (bezel-toggle-appearance)
      (should (bezel-palette-dark-p))
      (bezel-toggle-appearance)
      (should-not (bezel-palette-dark-p))
      (should (equal custom-enabled-themes '(ef-reverie)))
      (should (= applied 2))
      (setq bezel-compact-mode nil)
      (should-error (bezel-toggle-appearance) :type 'user-error))))

(ert-deftest bezel-appearance-respects-profile-switch ()
  (let* ((custom-enabled-themes '(bezel-compact ef-dream))
         (bezel--appearance nil) called
         (bezel-appearance-function (lambda (mode) (setq called mode))))
    (bezel-toggle-appearance)
    (should (eq called 'light))
    (should-not bezel--appearance)))

(ert-deftest bezel-appearance-only-shows-available-controls ()
  (let ((bezel-compact-mode t))
    (cl-letf (((symbol-function 'bezel--roost-available-p) #'ignore))
      (let ((rows (bezel-settings--rows)))
        (should-not (member "Roost" rows))
        (should (eq (nth 4 (assoc "Dark appearance" rows)) 'bezel-toggle-appearance))))))

(ert-deftest bezel-panel-preserves-live-status-light ()
  (let* ((id (cons 'panel "sample"))
         (dot (propertize "●" 'roost-light id 'display '(image :type canvas))) seen)
    (cl-letf (((symbol-function 'roost--light-behind)
               (lambda (key face) (setq seen (list key face)))))
      (should (eq dot (bezel-panel--header-light dot)))
      (should (equal seen (list id 'header-line)))
      (setq seen nil)
      (should (equal "●" (bezel-panel--header-light "●")))
      (should-not seen))))

(ert-deftest bezel-settings-follow-external-commands-and-keep-point ()
  (let ((bezel--settings-changed-hook nil) (enable-theme-functions nil)
        (bezel-settings--buffers nil) (bezel-compact-mode t)
        (bezel--appearance 'light) (bezel-appearance-function nil)
        (bezel-sidebar-show-activity t))
    (cl-letf (((symbol-function 'bezel--roost-available-p) #'always)
              ((symbol-function 'bezel-roost--refresh) #'ignore))
      ;; Ordinary buffers run kill hooks.  `with-temp-buffer' inhibits them.
      (let ((panel (generate-new-buffer " *Bezel test*")))
        (unwind-protect
            (with-current-buffer panel
              (bezel-settings-mode)
              (bezel-settings--render)
              (forward-button 1)
              (should (eq (button-get (button-at (point)) 'bezel-command) 'bezel-toggle-appearance))
              (should (string-match-p "Dark appearance  Off" (buffer-string)))
              (setq bezel--appearance 'dark)
              (with-temp-buffer (run-hook-with-args 'enable-theme-functions 'bezel-compact))
              (should (string-match-p "Dark appearance  On" (buffer-string)))
              (should (string-match-p "Activity indicators  On" (buffer-string)))
              (with-temp-buffer (bezel-compact-toggle-activity))
              (should (string-match-p "Activity indicators  Off" (buffer-string)))
              (should (eq (button-get (button-at (point)) 'bezel-command) 'bezel-toggle-appearance))
              (should-not (buffer-modified-p)))
          (kill-buffer panel)))
      (should-not bezel-settings--buffers)
      (should-not (memq #'bezel-settings--sync enable-theme-functions))
      (should-not bezel--settings-changed-hook))))

;;; bezel-appearance-test.el ends here

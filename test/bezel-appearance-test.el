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

;;; bezel-appearance-test.el ends here

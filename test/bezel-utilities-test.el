;;; bezel-utilities-test.el --- Built-in utility face tests  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'color)
(require 'tab-bar)
(require 'bezel-utilities)

(ert-deftest bezel-utilities-built-in-faces-keep-the-text-grid ()
  (dolist (library '(ibuffer bookmark diary-lib tabulated-list proced vc-dir))
    (require library))
  (dolist (dark '(nil t))
    (let ((faces (bezel-utilities--faces dark)))
      (should (= (length faces) (length (delete-dups (mapcar #'car faces)))))
      (pcase-dolist (`(,name ((t ,attrs))) faces)
        ;; Theme specs for later Emacs releases are simply deferred.
        (unless (or (and (< emacs-major-version 31)
                         (memq name '(ibuffer-marked ibuffer-deletion ibuffer-title
                                      ibuffer-filter-group-name vc-dir-header-urgent-value)))
                    (and (< emacs-major-version 32)
                         (eq name 'vc-dir-key-binding-hint-label)))
          (should (facep name)))
        (unless (or (eq name 'menu) (string-prefix-p "tab-bar" (symbol-name name)))
          (dolist (key '(:family :height :width :box))
            (should-not (plist-member attrs key))))))))

(ert-deftest bezel-utilities-tabs-retain-geometry-and-user-settings ()
  (let ((bezel-sans-family "Test Sans"))
    (dolist (tab-bar-mode '(nil t))
      (let ((enabled tab-bar-mode)
            (format-before (copy-tree tab-bar-format)))
        (dolist (dark '(nil t))
          (let* ((faces (bezel-utilities--faces dark))
                 (active (cadr (caadr (assq 'tab-bar-tab faces))))
                 (inactive (cadr (caadr (assq 'tab-bar-tab-inactive faces)))))
            (should-not (equal (plist-get active :background)
                               (plist-get inactive :background)))
            (should (equal (plist-get active :family) bezel-sans-family))
            (pcase-dolist (`(,name ((t ,attrs))) faces)
              (when (string-prefix-p "tab-bar" (symbol-name name))
                (should (= (plist-get (plist-get attrs :box) :line-width) 3))
                (dolist (key '(:family :height :weight))
                  (should (equal (plist-get active key) (plist-get attrs key))))))))
        (should (eq enabled tab-bar-mode))
        (should (equal format-before tab-bar-format))))))

(defun bezel-utilities-test--luminance (hex)
  ;; Batch frames can quantize a color to the terminal's limited palette.
  (cadr (apply #'color-srgb-to-xyz
               (mapcar (lambda (i) (/ (string-to-number (substring hex i (+ i 2)) 16)
                                      255.0))
                       '(1 3 5)))))

(ert-deftest bezel-utilities-contrast-and-overlapping-markers ()
  (dolist (dark '(nil t))
    (let ((faces (bezel-utilities--faces dark)))
      (cl-labels
          ((attr (face key) (plist-get (cadr (caadr (assq face faces))) key))
           (check (fg bg)
             (let ((a (+ 0.05 (bezel-utilities-test--luminance fg)))
                   (b (+ 0.05 (bezel-utilities-test--luminance bg))))
               (should (>= (/ (max a b) (min a b)) 4.5)))))
        (should-not (equal (attr 'ibuffer-marked :background)
                           (attr 'ibuffer-deletion :background)))
        (should (attr 'calendar-today :underline))
        (should-not (attr 'calendar-today :foreground))
        (should-not (attr 'calendar-today :background))
        (check (attr 'diary :foreground) (attr 'holiday :background))
        (dolist (face (mapcar #'car faces))
          (when-let* ((fg (attr face :foreground)))
            (check fg (or (attr face :background)
                          (nth (if dark 2 1) (assq 'bg bezel--colors))))))))))

(provide 'bezel-utilities-test)
;;; bezel-utilities-test.el ends here

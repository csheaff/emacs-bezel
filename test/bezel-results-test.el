;;; bezel-results-test.el --- Native result semantics  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'compile)
(require 'grep)
(require 'bezel-results)

(ert-deftest bezel-results-search-and-diagnostic-roles ()
  (dolist (dark '(nil t))
    (let ((faces (bezel-results--faces dark)))
      (cl-labels ((attr (face key) (plist-get (cadr (caadr (assq face faces))) key)))
        (should (= 4 (length (delete-dups
                              (mapcar (lambda (face) (attr face :background))
                                      '(isearch lazy-highlight match isearch-fail))))))
        (should (equal (attr 'isearch :background) (attr 'query-replace :background)))
        (should-not (equal (attr 'query-replace-preview :background)
                           (attr 'query-replace-preview-match :background)))
        (dolist (wave '(flymake-error flymake-warning flymake-note))
          (should (eq (plist-get (attr wave :underline) :style) 'wave))
          (should-not (attr wave :foreground)))
        (dolist (face '(match xref-match isearch compilation-column-number))
          (should-not (attr face :family))
          (should-not (attr face :box)))))))

(ert-deftest bezel-results-occur-keeps-targets-and-cleans-up ()
  (let ((name (generate-new-buffer-name "*bezel-occur-test*"))
        (next-error-last-buffer nil)
        (occur-hook nil)
        (bezel-results--active nil))
    (save-window-excursion
      (unwind-protect
          (with-temp-buffer
            (insert "first needle\nsecond needle\n")
            (bezel-results--install t)
            (occur-1 "needle" nil (list (current-buffer)) name)
            (with-current-buffer name
              (let ((text (buffer-string)) (map (current-local-map)))
                (should (= 2 (length bezel-results--headers)))
                (should (eq 'bezel-results-count (get-char-property 1 'face)))
                (bezel-results--sync)
                (goto-char (point-min))
                (forward-line)
                (search-forward "needle")
                (should (get-text-property (1- (point)) 'occur-target))
                (should-not (overlays-at (1- (point))))
                (bezel-results--install nil)
                (bezel-results--sync)
                (should-not (overlays-at 1))
                (should-not (memq #'bezel-results--clear-headers change-major-mode-hook))
                (should (eq map (current-local-map)))
                (should (equal-including-properties text (buffer-string)))
                (should-not (buffer-modified-p))
                (bezel-results--install t)
                (bezel-results--sync)
                (occur-edit-mode)
                (should-not (overlays-at 1)))))
        (when (get-buffer name) (kill-buffer name))))))

(ert-deftest bezel-results-compile-styles-only-parsed-diagnostics ()
  (with-temp-buffer
    (compilation-mode)
    (let ((bezel-results--active t)
          (inhibit-read-only t)
          (text (concat "src/main.c:9:4: error: unknown type\n"
                        "src/test.c:7:2: warning: unused\n"
                        "src/test.c:7:3: note: declared here\n"
                        "ordinary output: error: no location\n")))
      (insert text)
      (bezel-results--sync)
      (bezel-results--sync)
      (font-lock-ensure)
      (goto-char (point-min))
      (dolist (face '(compilation-error compilation-warning bezel-results-note))
        (search-forward ": ")
        (should (equal (get-text-property (point) 'face) (list face)))
        (should (get-text-property (point) 'compilation-message))
        (should (get-text-property (point) 'keymap))
        (forward-line))
      (search-forward ": ")
      (should-not (get-text-property (point) 'face))
      (setq bezel-results--active nil)
      (bezel-results--sync)
      (font-lock-ensure)
      (goto-char (point-min))
      (search-forward ": ")
      (should-not (get-text-property (point) 'face))
      (should (get-text-property (point) 'compilation-message))
      (should (equal text (buffer-string))))))

(ert-deftest bezel-results-grep-never-treats-hits-as-build-errors ()
  (with-temp-buffer
    (grep-mode)
    (let ((bezel-results--active t))
      (face-remap-add-relative 'underline :weight 'medium)
      (let ((before (copy-tree face-remapping-alist)))
        (bezel-results--sync)
        (should-not bezel-results--keywords-p)
        (should (assq 'compilation-info face-remapping-alist))
        (setq bezel-results--active nil)
        (bezel-results--sync)
        (should (equal before face-remapping-alist))))))

(provide 'bezel-results-test)
;;; bezel-results-test.el ends here

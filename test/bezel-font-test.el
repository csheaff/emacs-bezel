;;; bezel-font-test.el --- Portable font settings  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'bezel-compact)

(ert-deftest bezel-font-defaults ()
  (should (custom-variable-p 'bezel-sans-family))
  (should (custom-variable-p 'bezel-mono-family))
  (should (equal bezel-sans-family
                 (if (eq system-type 'darwin) "Helvetica Neue" "Sans Serif")))
  (should (equal bezel-mono-family
                 (if (eq system-type 'darwin) "FiraCode Nerd Font Mono" "Monospace")))
  (let ((bezel-sans-family "Sans Serif"))
    (should (equal (bezel--svg-font-family) "sans-serif"))))

(ert-deftest bezel-font-overrides-preserve-grid ()
  (let ((bezel-sans-family "Sample Sans")
        (bezel-mono-family "Sample Mono"))
    (dolist (dark '(nil t))
      (let ((specs (bezel-compact--palette dark)))
        (cl-flet ((family (face) (plist-get (cadr (caadr (assq face specs))) :family)))
          (should (equal (family 'variable-pitch) "Sample Sans"))
          (should (equal (family 'roost-field) "Sample Mono"))
          (should-not (family 'default))
          (should-not (family 'ghostel-default)))))))

(ert-deftest bezel-font-tabs-and-badges-use-escaped-family ()
  (let ((bezel-sans-family "A&B's <\"Face\">")
        (attr "font-family='A&amp;B&apos;s &lt;&quot;Face&quot;&gt;, sans-serif'")
        (tab-line-close-modified-button-show nil)
        (label (concat (propertize "File" 'tab (current-buffer) 'keymap tab-line-tab-map)
                       (propertize "×" 'keymap tab-line-tab-close-map)))
        measured)
    (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t))
              ((symbol-function 'image-type-available-p) (lambda (_) t))
              ((symbol-function 'create-image) (lambda (svg &rest _) svg))
              ((symbol-function 'roost--tint) (lambda (_) "#abcdef"))
              ((symbol-function 'face-foreground) (lambda (&rest _) "#000000"))
              ((symbol-function 'string-pixel-width)
               (lambda (text)
                 (setq measured (plist-get (get-text-property 0 'face text) :family))
                 30))
              ((symbol-function 'bezel-chrome--image) (lambda (_w _h svg) svg)))
      (let ((tab (bezel-chrome--tab label)))
        (should (equal measured bezel-sans-family))
        (should (string-search attr (get-text-property 0 'display tab))))
      (should (string-search attr (bezel-roost--badge "2 waiting" 'warning t))))))

;;; bezel-font-test.el ends here

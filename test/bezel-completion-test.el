;;; bezel-completion-test.el --- Minibuffer display contracts -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'bezel-completion)
(defvar vertico--metadata)

(defmacro bezel-completion-test--graphics (&rest body)
  (declare (indent 0))
  `(cl-letf (((symbol-function 'bezel-chrome--svg-p) (lambda () t))
             ((symbol-function 'bezel-chrome--image)
              (lambda (w h text) (list 'image :width w :height h :data text))))
     ,@body))

(ert-deftest bezel-completion-preserves-icons-matches-and-mouse-targets ()
  (bezel-completion-test--graphics
    (let* ((vertico--metadata '(metadata (category . file)))
           (line (concat (propertize "i " 'face '(:family "Icon font"))
                         (propertize "note" 'face 'orderless-match-face-0) ".org\n")))
      (add-face-text-property 0 (length line) 'vertico-current t line)
      (add-text-properties 0 (1- (length line))
                           '(keymap vertico-mouse-map vertico-mouse--index 3
                             mouse-face vertico-mouse help-echo "Open file") line)
      (let* ((before (copy-sequence line))
             (row (bezel-completion--row line)))
        (should (equal-including-properties before line))
        (should (equal line (substring row 1)))
        (should (eq (car (get-text-property 0 'display row)) 'image))
        (should (equal (car (get-text-property 1 'face row)) '(:family "Icon font")))
        (should (memq 'orderless-match-face-0 (get-text-property 3 'face row)))
        (dolist (p '(keymap vertico-mouse--index mouse-face help-echo))
          (should-not (text-property-not-all 0 (1- (length row)) p
                                             (get-text-property 0 p before) row)))))))

(ert-deftest bezel-completion-docs-preserve-the-common-right-column ()
  (bezel-completion-test--graphics
    (let* ((vertico--metadata '(metadata (category . command)))
           (gap (propertize " " 'marginalia--align t 'display '(space :align-to (+ right -20)))))
      (dolist (doc '("Open file" "Visit an existing file"))
        (let* ((line (concat "find-file" gap
                             (propertize (format "%-25s" doc) 'face 'marginalia-documentation) "\n"))
               (row (bezel-completion--row line)))
          (should (equal (get-text-property 10 'display row) '(space :align-to (+ right -20))))
          (should (equal-including-properties (substring line 9) (substring row 10)))
          (should (equal (plist-get (get-text-property 1 'face row) :family)
                         bezel-sans-family)))))))

(ert-deftest bezel-completion-keep-fixed-width-fields-and-source-lines ()
  (bezel-completion-test--graphics
    (let* ((vertico--metadata '(metadata (category . file)))
           (line (concat "notes " (propertize " " 'marginalia--align t)
                         (propertize "0644  12k" 'face 'marginalia-size) "\n"))
           (row (bezel-completion--row line)))
      (should (equal-including-properties (substring line 6) (substring row 7))))
    (let ((vertico--metadata '(metadata (category . consult-location)))
          (line (concat (propertize "42 " 'face 'consult-line-number) "(message x)\n")))
      (should (equal-including-properties line (substring (bezel-completion--row line) 1))))))

(ert-deftest bezel-completion-count-keeps-custom-formats-and-disabling ()
  (bezel-completion-test--graphics
    (let* ((text (propertize "*/32 " 'help-echo "Prompt selected"))
           (count (bezel-completion--count text)))
      (should (equal text (substring count 1)))
      (should (equal (get-text-property 1 'help-echo count) "Prompt selected"))
      (should-not (get-text-property 0 'face text))
      (should (equal "" (bezel-completion--count ""))))))

(ert-deftest bezel-completion-plain-renderers-return-original-input ()
  (cl-letf (((symbol-function 'bezel-chrome--svg-p) (lambda () nil)))
    (let ((line "file\n") (count "1/73 "))
      (should (eq (bezel-completion--row line) line))
      (should (eq (bezel-completion--count count) count)))))

(ert-deftest bezel-completion-palettes-keep-match-terms-distinct ()
  (dolist (dark '(nil t))
    (let* ((faces (bezel-completion--faces dark))
           (palette (lambda (f prop)
                      (plist-get (cadr (caadr (assq f faces))) prop))))
      (should (funcall palette 'vertico-current :extend))
      (should (equal (funcall palette 'vertico-current :background)
                     (nth (if dark 2 1) (assq 'wash bezel--colors))))
      (should (= 4 (length (delete-dups
                             (mapcar (lambda (f) (funcall palette f :foreground))
                                     '(orderless-match-face-0 orderless-match-face-1
                                       orderless-match-face-2 orderless-match-face-3)))))))))

;;; bezel-completion-test.el ends here

;;; bezel-magit-view-test.el --- Magit desktop presentation tests -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'ert)
(require 'bezel-magit)

(defun bezel-magit-test--apply-faces ()
  "Exercise Magit's remaps without installing Magit or defining global faces."
  (cl-letf (((symbol-function 'facep)
             (lambda (face)
               (memq face '(magit-diff-file-heading magit-diff-file-heading-highlight
                            magit-diff-hunk-heading magit-diff-hunk-heading-highlight)))))
    (bezel-magit--faces)))

(ert-deftest bezel-magit-diffstat-highlight-preserves-grid-and-colors ()
  (dolist (bezel--appearance '(light dark))
    (with-temp-buffer
      (bezel-magit-test--apply-faces)
      (let ((style (cadr (assq 'magit-diff-file-heading-highlight face-remapping-alist))))
        (should (equal (plist-get style :background) (bezel-chrome--color 'active)))
        (should (plist-get style :extend))
        (dolist (key '(:family :height :weight :foreground :slant :inherit :width))
          (should-not (plist-member style key)))))))

(ert-deftest bezel-magit-file-and-hunk-headings-keep-their-fonts ()
  (with-temp-buffer
    (bezel-magit-test--apply-faces)
    (let ((file (cadr (assq 'magit-diff-file-heading face-remapping-alist))))
      (should (equal (plist-get file :family) bezel-sans-family))
      (should (eq (plist-get file :weight) 'medium)))
    (dolist (face '(magit-diff-hunk-heading magit-diff-hunk-heading-highlight))
      (let ((hunk (cadr (assq face face-remapping-alist))))
        (should (equal (plist-get hunk :family) bezel-mono-family))
        (should (= (plist-get hunk :height) 115))))))

(ert-deftest bezel-magit-reset-preserves-external-highlight-remap ()
  (with-temp-buffer
    (let* ((face 'magit-diff-file-heading-highlight)
           (cookie (face-remap-add-relative face :foreground "blue"))
           (before (copy-tree (assq face face-remapping-alist))))
      (dotimes (_ 3)
        (bezel-magit-test--apply-faces)
        (bezel-magit--reset)
        (should (equal before (assq face face-remapping-alist))))
      (face-remap-remove-relative cookie))))

(ert-deftest bezel-magit-section-keys-and-grid ()
  (with-temp-buffer
    (setq major-mode 'magit-status-mode)
    (let ((map (make-sparse-keymap)))
      (insert (propertize "Head:     " 'magit-section 'head)
              (propertize "topic" 'magit-section 'head 'font-lock-face 'magit-branch-local)
              (propertize " Subject\n" 'magit-section 'head)
              (propertize "Unstaged changes" 'magit-section 'changes
                          'font-lock-face 'magit-section-heading)
              (propertize " (2)\n" 'magit-section 'changes
                          'font-lock-face 'magit-section-child-count)
              (propertize "modified   dir/test.el\n" 'magit-section 'file
                          'font-lock-face 'magit-diff-file-heading 'keymap map)
              (propertize "@@ -1 +1 @@\n-before\n+modified   dir/test.el\n" 'magit-section 'hunk
                          'font-lock-face 'magit-diff-hunk-heading))
      (goto-char (point-min))
      (search-forward "dir/test.el")
      (let ((file (line-beginning-position)) (pos (point))
            (raw (buffer-string)) (external (make-overlay 1 2))
            (buffer-read-only t))
        (set-buffer-modified-p nil)
        (cl-letf (((symbol-function 'bezel-chrome--image)
                   (lambda (_w _h contents) (list 'image contents))))
          (bezel-magit--decorate))
        (should-not (buffer-modified-p))
        (should (= pos (point)))
        (should (equal-including-properties raw (buffer-string)))
        (should (eq (get-char-property file 'keymap) map))
        (should (eq (car-safe (get-char-property file 'display)) 'image))
        (should (eq (car-safe (get-char-property (- file 3) 'display)) 'image))
        (should (equal (get-char-property 7 'display) '(space :align-to (55))))
        (should-not (get-char-property (- (point-max) 9) 'display))
        (bezel-magit--reset)
        (should-not (get-char-property file 'display))
        (should (eq (overlay-buffer external) (current-buffer)))))))

(ert-deftest bezel-magit-custom-formatter-untouched ()
  (with-temp-buffer
    (insert (propertize "modified   module.el" 'display "custom"))
    (goto-char 1)
    (cl-letf (((symbol-function 'bezel-chrome--image) (lambda (&rest _) '(image))))
      (bezel-magit--file 1 (point-max)))
    (should (equal (get-char-property 1 'display) "custom"))
    (should-not bezel-magit--decorations)))

(ert-deftest bezel-magit-preserves-collapsed-section ()
  (with-temp-buffer
    (insert (propertize "modified   src/name.el\n" 'font-lock-face 'magit-diff-file-heading
                        'magit-section 'file)
            (propertize "@@ -1 +2 @@\n+example\n" 'magit-section 'hunk))
    (let ((fold (make-overlay (line-beginning-position 0) (point-max))))
      (overlay-put fold 'invisible 'magit)
      (cl-letf (((symbol-function 'bezel-chrome--image) (lambda (&rest _) '(image))))
        (bezel-magit--decorate))
      (bezel-magit--reset)
      (should (eq (get-char-property (1- (point-max)) 'invisible) 'magit)))))
;;; bezel-magit-view-test.el ends here

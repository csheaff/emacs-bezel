;;; bezel-dired-view-test.el --- Compact listing checks -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'ert)
(require 'dired)
(require 'bezel-dired)

(ert-deftest bezel-dired-kind-uses-listing-only ()
  (should (eq (bezel-dired--kind ?d "folder.md") 'folder))
  (should (eq (bezel-dired--kind ?l "alias") 'link))
  (should (eq (bezel-dired--kind ?- "README.MD") 'notes))
  (should (eq (bezel-dired--kind ?- "lisp/a file.el") 'code))
  (should (eq (bezel-dired--kind ?- "something") 'file)))

(ert-deftest bezel-dired-reversible-listing ()
  (with-temp-buffer
    (setq major-mode 'dired-mode)
    (insert "  /tmp/demo:\n")
    (insert (propertize "* -rw-r--r-- 1 user 20 Jun 12 18:23 "
                        'invisible 'dired-hide-details-detail))
    (let* ((start (point)) (map (make-sparse-keymap)) (bezel-dired--active t))
      (insert (propertize "a/b file.el" 'dired-filename t 'keymap map))
      (insert "\n")
      (let ((foreign (make-overlay start (+ start 2)))
            (source (buffer-string)) (where (point)))
        (overlay-put foreign 'face 'shadow)
        (set-buffer-modified-p nil)
        (cl-letf (((symbol-function 'bezel-chrome--image)
                   (lambda (&rest _) '(image :type svg))))
          (bezel-dired--region 1 (point-max))
          (let ((count (length (overlays-in 1 (point-max)))))
            (should (> count 1))
            (bezel-dired--region 1 (point-max))
            (should (= count (length (overlays-in 1 (point-max))))))
          (should (eq 'image (car-safe (get-char-property (1- start) 'display))))
          (should (eq map (get-char-property start 'keymap)))
          (should (= (point) where))
          (should (equal-including-properties source (buffer-string)))
          (should-not (buffer-modified-p))
          (bezel-dired--clear)
          (should (equal (overlays-in 1 (point-max)) (list foreign)))
          (should (equal-including-properties source (buffer-string))))))))

(ert-deftest bezel-dired-keeps-sidebar-untouched ()
  (with-temp-buffer
    (setq major-mode 'dired-sidebar-mode)
    (let ((bezel-compact-mode t))
      (bezel-dired--style)
      (should-not bezel-dired--active))))
;;; bezel-dired-view-test.el ends here

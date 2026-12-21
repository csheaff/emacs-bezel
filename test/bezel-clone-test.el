;;; bezel-clone-test.el --- Ownership when cloning styled buffers  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'bezel-clone)
(require 'bezel-writing)
(require 'bezel-reference)
(defvar bezel-compact-mode nil)

(defmacro bezel-clone-test--with-hooks (&rest body)
  (declare (indent 0))
  `(let ((bezel-compact-mode t)
         (clone-indirect-buffer-hook (copy-sequence clone-indirect-buffer-hook))
         (clone-buffer-hook (copy-sequence clone-buffer-hook)))
     (unwind-protect
         (progn (bezel-clone--install t) ,@body)
       (bezel-clone--install nil))
     (dolist (hook (list clone-buffer-hook clone-indirect-buffer-hook))
       (should-not (memq #'bezel-clone--remember hook))
       (should-not (memq #'bezel-clone--finish hook)))))

(ert-deftest bezel-clone-indirect-refresh-and-disable ()
  (bezel-clone-test--with-hooks
    (with-temp-buffer
      (text-mode)
      (setq-local line-spacing 3)
      (let* ((user (face-remap-add-relative 'default :family bezel-sans-family :height 135))
             (before (copy-tree face-remapping-alist)))
        (bezel-writing--sync)
        (let ((styled (copy-tree face-remapping-alist))
              (user-index (cl-position (cdr user) (assq 'default face-remapping-alist)
                                       :test #'eq)))
          (with-current-buffer (clone-indirect-buffer nil nil)
            (should-not bezel-clone--source)
            (let ((cloned-user (nth user-index (assq 'default face-remapping-alist))))
              (bezel-writing--sync)
              (should (equal styled face-remapping-alist))
              (face-remap-add-relative 'default :weight 'medium)
              (let ((bezel-compact-mode nil)) (bezel-writing--sync))
              (let ((entry (assq 'default face-remapping-alist)))
                (should (member '(:weight medium) entry))
                (should (memq cloned-user entry))
                (should (= 4 (length entry))))
              (should (= line-spacing 3))))
          (should (equal styled face-remapping-alist)))
        (setq bezel-compact-mode nil)
        (bezel-writing--sync)
        (should (equal before face-remapping-alist))
        (face-remap-remove-relative user)
        (should-not face-remapping-alist)))))

(ert-deftest bezel-clone-indirect-overlays-and-single-cookie ()
  (bezel-clone-test--with-hooks
    (with-temp-buffer
      (insert "Title\nDocumentation\n")
      (bezel-reference--mark 1 6 'bezel-reference-title)
      (setq bezel-reference--keys (face-remap-add-relative 'help-key-binding :weight 'medium))
      (let ((foreign (make-overlay 1 6)))
        (overlay-put foreign 'face 'bold)
        (add-hook 'clone-indirect-buffer-hook
                  (lambda () (face-remap-add-relative 'help-key-binding :slant 'italic)) 50)
        (narrow-to-region 7 (point-max))
        (with-current-buffer (clone-indirect-buffer nil nil)
          (should (= 7 (point-min)))
          (should (eq (current-buffer) (overlay-buffer (car bezel-reference--decorations))))
          (bezel-reference--reset)
          (widen)
          (should (equal face-remapping-alist
                         '((help-key-binding (:slant italic) help-key-binding))))
          (should (= 1 (length (overlays-at 1))))
          (should (eq 'bold (get-char-property 1 'face))))
        (widen)
        (should (= 2 (length (overlays-at 1))))
        (should (assq 'help-key-binding face-remapping-alist))
        (bezel-reference--reset)
        (should (equal (list foreign) (overlays-at 1)))))))

(ert-deftest bezel-clone-direct-keeps-original-handles ()
  (bezel-clone-test--with-hooks
    (with-temp-buffer
      (text-mode)
      (insert "Title")
      (bezel-reference--mark 1 6 'bezel-reference-title)
      (face-remap-add-relative 'default :weight 'medium)
      (bezel-writing--sync)
      (let ((before (copy-tree face-remapping-alist))
            (copy (clone-buffer nil nil)))
        (unwind-protect
            (with-current-buffer copy
              (should-not bezel-reference--decorations)
              (setq bezel-compact-mode nil)
              (bezel-writing--sync)
              (should (equal face-remapping-alist '((default (:weight medium) default)))))
          (kill-buffer copy))
        (should (equal before face-remapping-alist))
        (should (eq (get-char-property 1 'face) 'bezel-reference-title))))))

(provide 'bezel-clone-test)
;;; bezel-clone-test.el ends here

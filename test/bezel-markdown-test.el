;;; bezel-markdown-test.el --- Markdown Modern delimiter checks  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'bezel-markdown)
(defvar markdown-modern--rendering-enabled)
(defvar markdown-modern--revealed-region)
(declare-function markdown-modern-mode "markdown-modern")
(declare-function markdown-modern--update-reveal "markdown-modern")
(declare-function treesit-language-available-p "treesit.c")

(defconst bezel-markdown-test--args
  '((("Name" "Cost") (" :-- " "\t---: ") ("A" "2") ("B" "4"))
    ((1 12 nil t) (13 25 nil t) (26 32 nil t) (33 39 nil t))
    (4 4)))

(ert-deftest bezel-markdown-only-changes-flags ()
  (with-temp-buffer
    (setq-local major-mode 'markdown-modern-mode bezel-markdown--active t
                markdown-modern--rendering-enabled t)
    (let* ((args (copy-tree bezel-markdown-test--args))
           (fixed (bezel-markdown--table args)))
      (should (eq (car args) (car fixed)))
      (should (eq (caddr args) (caddr fixed)))
      (should (equal (cadr fixed)
                     '((1 12 nil t) (13 25 t nil) (26 32 nil nil) (33 39 nil nil))))
      (should (equal args bezel-markdown-test--args))
      (should (eq fixed (bezel-markdown--table fixed))))))

(ert-deftest bezel-markdown-unrelated-tables-pass-through ()
  (with-temp-buffer
    (let ((args bezel-markdown-test--args))
      (setq-local markdown-modern--rendering-enabled t bezel-markdown--active t)
      (should (eq args (bezel-markdown--table args)))
      (setq-local major-mode 'markdown-modern-mode markdown-modern--rendering-enabled nil)
      (should (eq args (bezel-markdown--table args)))
      (setq-local markdown-modern--rendering-enabled t)
      (dolist (cells '(("---" "--:") (" --" "pending") ("--- " ":::") (" " " --")
                       (" -- " 1) ("-- ")))
        (let ((copy (copy-tree args)))
          (setf (cadar copy) cells)
          (should (eq copy (bezel-markdown--table copy)))))
      (dolist (other (list nil '(1 2 3) (append args '(unexpected))
                           (list (car args) '((1 2) (3 4)) (caddr args))
                           (list (car args) (cadr args) '(4 new-format))))
        (should (eq other (bezel-markdown--table other)))))))

(ert-deftest bezel-markdown-lazy-activation-and-cleanup ()
  (let ((bezel-markdown--state nil))
    (unwind-protect
        (progn
          (bezel-markdown--install t)
          (bezel-markdown--install t)
          (with-temp-buffer
            (bezel-markdown--sync)
            (should (eq bezel-markdown--state 'pending))))
      (bezel-markdown--install nil))
    (should-not bezel-markdown--state)
    (should-not (advice-member-p #'bezel-markdown--table
                                  'markdown-modern-render--table-create-overlays))))

;; Also exercise the real renderer when it and both grammars are preloaded.
(when (and (bezel-markdown--supported-p)
           (treesit-language-available-p 'markdown)
           (treesit-language-available-p 'markdown-inline))
  (ert-deftest bezel-markdown-real-toggle-and-edit ()
    (with-temp-buffer
      (let ((source "# Notes\n\n| Name | Cost |\n| :--- | ---: |\n| Lime | 2 |\n")
            (bezel-markdown--state nil))
        (insert source)
        (goto-char (point-min))
        (markdown-modern-mode)
        (set-buffer-modified-p nil)
        (cl-labels
            ((row (line)
               (save-excursion
                 (goto-char (point-min))
                 (forward-line (1- line))
                 (cl-loop for ov in (overlays-at (point))
                          when (eq (overlay-get ov 'markdown-modern-type) 'table)
                          return (overlay-get ov 'display))))
             (toggle (on)
               (bezel-markdown--install on)
               (bezel-markdown--sync)
               (jit-lock-fontify-now (point-min) (point-max))))
          (unwind-protect
              (progn
                (toggle nil)
                (let ((original (row 4)))
                  (toggle t)
                  (should (string-prefix-p "├" (row 4)))
                  (should (eq 'markdown-modern-table-header (get-text-property 0 'face (row 3))))
                  (should (eq 'markdown-modern-table (get-text-property 0 'face (row 5))))
                  (forward-line 3)
                  (markdown-modern--update-reveal)
                  (should-not (row 4))
                  (let ((reveal markdown-modern--revealed-region)
                        (pos (point)))
                    (should reveal)
                    (toggle nil)
                    (toggle t)
                    (should (equal reveal markdown-modern--revealed-region))
                    (should (= pos (point)))
                    (should-not (row 4)))
                  (goto-char (point-min))
                  (markdown-modern--update-reveal)
                  (should (string-prefix-p "├" (row 4)))
                  (toggle nil)
                  (should (equal-including-properties original (row 4)))
                  (should (equal source (buffer-string)))
                  (should-not (buffer-modified-p))))
            (bezel-markdown--install nil)))))))

;;; bezel-markdown-test.el ends here

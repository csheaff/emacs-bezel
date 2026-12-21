;;; bezel-markdown.el --- Markdown Modern 2.0 table compatibility  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'jit-lock)

(defvar markdown-modern--rendering-enabled)
(defvar markdown-modern-render--overlays)
(declare-function markdown-modern-render--table-create-overlays
                  "markdown-modern-render" (rows row-info widths))
(defvar bezel-markdown--state nil)
(defvar-local bezel-markdown--active nil)

(defun bezel-markdown--supported-p ()
  "Recognize the installed 2.0.0 renderer only when its source is available."
  ;; This version has no runtime version constant or table renderer hook.
  ;; Check once on first use.  Avoid loading Markdown, running mode hooks or
  ;; looking up the source on a remote filesystem.
  (when-let* (((featurep 'markdown-modern))
              ((fboundp 'markdown-modern-render--table-create-overlays))
              ((equal (func-arity #'markdown-modern-render--table-create-overlays)
                      '(3 . 3)))
              (file (symbol-file 'markdown-modern-mode 'defun))
              ((file-name-absolute-p file))
              ((not (file-remote-p file)))
              ((string-match-p "/markdown-modern\\.elc?\\'" file)))
    (condition-case nil
        (with-temp-buffer
          (insert-file-contents-literally
           (file-name-with-extension file "el") nil 0 2048)
          (goto-char (point-min))
          (re-search-forward "^;; Version: 2\\.0\\.0[ \t]*$" nil t))
      (file-error nil))))

(defun bezel-markdown--padded-rule-p (cells)
  "Return non-nil for a list of delimiter CELLS with whitespace padding."
  (and (consp cells) (proper-list-p cells)
       (cl-every (lambda (s) (and (stringp s)
                                  (string-match-p "\\`[ \t]*:?-+:?[ \t]*\\'" s)))
                 cells)
       (cl-some (lambda (s) (string-match-p "[ \t]" s)) cells)))

(defun bezel-markdown--table (args)
  "Repair only the missed delimiter flags in native table renderer ARGS.
2.0.0 treats every row as a header when spaces surround the delimiter
cells.  Leave the source, computed column widths and reveal logic alone."
  (pcase args
    (`(,rows ,info ,widths)
     (if (and bezel-markdown--active (eq major-mode 'markdown-modern-mode)
              (bound-and-true-p markdown-modern--rendering-enabled)
              (proper-list-p rows) (bezel-markdown--padded-rule-p (cadr rows))
              (proper-list-p (car rows)) (proper-list-p widths)
              (= (length (car rows)) (length (cadr rows)) (length widths))
              (cl-every #'natnump widths)
              (proper-list-p info) (= (length rows) (length info))
              (cl-every (lambda (row)
                          (pcase row
                            (`(,(pred integerp) ,(pred integerp) nil t) t)))
                        info))
         (list rows
               (cons (car info)
                     (cl-loop for (beg end) in (cdr info) for i from 0
                              collect (list beg end (zerop i) nil)))
               widths)
       args))
    (_ args)))

(defun bezel-markdown--sync ()
  "Update existing rendered table rows on the next native redisplay."
  (when (eq major-mode 'markdown-modern-mode)
    (when (and (eq bezel-markdown--state 'pending) (featurep 'markdown-modern))
      (if (bezel-markdown--supported-p)
          (progn
            (advice-add 'markdown-modern-render--table-create-overlays
                        :filter-args #'bezel-markdown--table)
            (setq bezel-markdown--state 'installed))
        (setq bezel-markdown--state 'unsupported)))
    (let ((active (eq bezel-markdown--state 'installed)))
      (unless (eq bezel-markdown--active active)
        (setq bezel-markdown--active active)
        ;; Invalidate only previously displayed rows.  The package's JIT
        ;; callback restores the active row using its own reveal state.
        (when (bound-and-true-p markdown-modern--rendering-enabled)
          (dolist (ov (bound-and-true-p markdown-modern-render--overlays))
            (when (and (overlayp ov) (eq (overlay-buffer ov) (current-buffer))
                       (memq (overlay-get ov 'markdown-modern-type) '(table table-edit)))
              (jit-lock-refontify (overlay-start ov) (overlay-end ov)))))))))

(defun bezel-markdown--install (on)
  "Arm compatibility on first use when ON, or remove it on disable."
  (if on
      (unless bezel-markdown--state (setq bezel-markdown--state 'pending))
    (when (eq bezel-markdown--state 'installed)
      (advice-remove 'markdown-modern-render--table-create-overlays #'bezel-markdown--table))
    (setq bezel-markdown--state nil)))

(provide 'bezel-markdown)
;;; bezel-markdown.el ends here

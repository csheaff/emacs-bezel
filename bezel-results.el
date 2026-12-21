;;; bezel-results.el --- Search, build output and diagnostics  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'bezel-palette)

(defface bezel-results-heading '((t :inherit default))
  "Heading for a group of matches in one source buffer." :group 'faces)
(defface bezel-results-count '((t :inherit bezel-results-heading))
  "Match count in a result heading." :group 'faces)
(defface bezel-results-note '((t :inherit compilation-info))
  "Informational diagnostic label." :group 'faces)

(defun bezel-results--faces (dark)
  "Return search and diagnostic faces for the DARK or light palette."
  (let (specs)
    (cl-labels
        ((color (role) (nth (if dark 2 1) (assq role bezel--colors)))
         (style (faces &rest attrs)
           (dolist (face (ensure-list faces))
             (push (list face (list (list t attrs))) specs)))
         (hit (faces fg bg)
           (style faces :inherit nil :foreground (color fg) :background (color bg)
                  :weight 'semi-bold :box nil :inverse-video nil)))
      ;; No borders or changes in advance width while typing a query.
      (hit '(isearch query-replace) 'bg 'accent)
      (hit 'isearch-group-1 'bg 'fn)
      (hit 'isearch-group-2 'bg 'key)
      (hit '(isearch-fail query-replace-preview-match) 'bad 'del)
      (hit 'query-replace-preview 'good 'add)
      (hit '(match xref-match) 'accent 'wash)
      (style 'lazy-highlight :foreground (color 'str) :background (color 'add)
             :inverse-video nil :box nil)
      (style 'next-error :background (color 'wash) :extend t)
      (style 'next-error-message :background (color 'active) :extend t)
      (style '(bezel-results-heading xref-file-header grep-heading)
             :family bezel-sans-family :height 130 :weight 'medium :extend t
             :foreground (color 'fg) :background (color 'bar) :underline nil)
      (style 'bezel-results-count :inherit 'bezel-results-heading
             :foreground (color 'accent) :weight 'bold)
      (style '(xref-line-number compilation-line-number compilation-column-number)
             :foreground (color 'muted) :weight 'normal :underline nil)
      (style '(compilation-error compilation-mode-line-fail flymake-error-echo)
             :foreground (color 'bad) :weight 'semi-bold :underline nil)
      (style '(compilation-warning compilation-mode-line-run flymake-warning-echo)
             :foreground (color 'num) :weight 'semi-bold :underline nil)
      (style '(compilation-info compilation-mode-line-exit)
             :foreground (color 'good) :weight 'medium :underline nil)
      (style '(bezel-results-note flymake-note-echo)
             :foreground (color 'fn) :weight 'semi-bold :underline nil)
      ;; Leave syntax highlighting visible beneath each diagnostic.
      (pcase-dolist (`(,role ,wave ,fringe ,inline)
                     '((bad flymake-error flymake-error-fringe flymake-error-inline)
                       (num flymake-warning flymake-warning-fringe flymake-warning-inline)
                       (fn flymake-note flymake-note-fringe flymake-note-inline)))
        (style wave :underline (list :style 'wave :color (color role)))
        (style fringe :foreground (color role))
        (style inline :family bezel-sans-family :height 120
               :foreground (color role) :weight 'medium)))
    specs))

(defvar bezel-results--active nil)
(defvar-local bezel-results--headers nil)
(defvar-local bezel-results--cookies nil)
(defvar-local bezel-results--keywords-p nil)

(defun bezel-results--clear-headers ()
  (remove-hook 'change-major-mode-hook #'bezel-results--clear-headers t)
  (mapc #'delete-overlay bezel-results--headers)
  (setq bezel-results--headers nil))

(defun bezel-results--occur ()
  "Accent native Occur totals, without changing matches or copied faces."
  (bezel-results--clear-headers)
  (when (and bezel-results--active (eq major-mode 'occur-mode)
             ;; A string requests an arbitrary collection, with no headings.
             (not (stringp (nth 1 occur-revert-arguments))))
    (save-excursion
      (save-match-data
        (save-restriction
          (widen)
          (goto-char (point-min))
          ;; Source lines have a padded numeric prefix and a colon.
          (while (re-search-forward "^\\([0-9]+\\) " nil t)
            (unless (get-text-property (match-beginning 1) 'occur-target)
              (let ((start (match-beginning 1)) (end (match-end 1)))
                (dolist (part (list (list start end 'bezel-results-count)
                                    (list end (line-beginning-position 2)
                                          'bezel-results-heading)))
                  (let ((ov (make-overlay (car part) (cadr part) nil t)))
                    (overlay-put ov 'face (nth 2 part))
                    (overlay-put ov 'evaporate t)
                    (push ov bezel-results--headers)))))))))
    (when bezel-results--headers
      (add-hook 'change-major-mode-hook #'bezel-results--clear-headers nil t))))

(defconst bezel-results--keywords
  ;; The native parser owns severity, links and mouse maps.  Only style
  ;; labels in its parsed ranges, never arbitrary occurrences in a log.
  '((":[ \t]+\\(fatal error\\|error\\|warning\\|note\\|info\\):"
     (1 (when (get-text-property (match-beginning 1) 'compilation-message)
          (pcase (downcase (match-string-no-properties 1))
            ((or "error" "fatal error") 'compilation-error)
            ("warning" 'compilation-warning)
            (_ 'bezel-results-note))) prepend))))

(defun bezel-results--sync ()
  "Apply and undo buffer-local result styling during the desktop refresh."
  (cond ((not bezel-results--active)
         (when bezel-results--headers (bezel-results--clear-headers)))
        ((and (eq major-mode 'occur-mode) (not bezel-results--headers))
         (bezel-results--occur)))
  (when (or bezel-results--cookies (derived-mode-p 'compilation-mode))
    (mapc #'face-remap-remove-relative bezel-results--cookies)
    (setq bezel-results--cookies nil)
    (when (and bezel-results--active (derived-mode-p 'compilation-mode))
      ;; Compilation adds an underline even to punctuation between fields.
      ;; Keep the mouse hover instead, retaining the exact clickable range.
      (push (face-remap-add-relative 'underline :underline nil)
            bezel-results--cookies)
      (when (derived-mode-p 'grep-mode)
        (push (face-remap-add-relative 'compilation-info :inherit 'font-lock-function-name-face)
              bezel-results--cookies))))
  (let ((wanted (and bezel-results--active (eq major-mode 'compilation-mode))))
    (unless (eq wanted bezel-results--keywords-p)
      (if wanted
          (font-lock-add-keywords nil bezel-results--keywords 'append)
        (font-lock-remove-keywords nil bezel-results--keywords))
      (setq bezel-results--keywords-p wanted)
      (font-lock-flush))))

(defun bezel-results--install (on)
  "Listen for regenerated Occur results when ON.
The global mode calls `bezel-results--sync' for new and existing buffers."
  (setq bezel-results--active on)
  (if on (add-hook 'occur-hook #'bezel-results--occur)
    (remove-hook 'occur-hook #'bezel-results--occur)))

(provide 'bezel-results)
;;; bezel-results.el ends here

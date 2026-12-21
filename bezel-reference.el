;;; bezel-reference.el --- Compact GNU reference and settings views -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

;; Keep GNU's text, buttons, editable widgets and column geometry.  Use the
;; standard semantic faces where available, including packages loaded later.
(require 'cl-lib)
(require 'bezel-palette)

(defface bezel-reference-title '((t :inherit bold))
  "Name of the symbol documented by Help." :group 'help)
(defface bezel-reference-signature '((t :inherit fixed-pitch))
  "Calling convention in a Help buffer." :group 'help)
(defface bezel-reference-caption '((t :inherit shadow))
  "Source and type information in Help." :group 'help)

(defun bezel-reference--faces (dark)
  "Return reference and settings face specifications for DARK or light."
  (let (specs)
    (cl-labels
        ((color (key) (nth (if dark 2 1) (assq key bezel--colors)))
         (paint (names fg &rest attrs)
           (dolist (face names)
             (push (list face `((t (:foreground ,(color fg) ,@attrs)))) specs)))
         (ui (names fg size weight &rest attrs)
           (apply #'paint names fg :family bezel-sans-family
                  :height size :weight weight :slant 'normal attrs)))
      (ui '(bezel-reference-title help-for-help-header shortdoc-heading
            info-title-1 custom-group-tag-1) 'fg 165 'medium :underline nil)
      (ui '(info-title-2 custom-group-tag) 'fg 150 'medium :underline nil)
      (ui '(shortdoc-section info-title-3 info-title-4 info-menu-header
            package-help-section-name custom-group-subtitle) 'fg 135 'medium
          :underline nil)
      (ui '(bezel-reference-caption) 'muted 125 'normal)
      (paint '(bezel-reference-signature) 'fn :background (color 'active)
             :extend t :weight 'medium)
      (paint '(help-argument-name) 'key :slant 'normal :weight 'medium)
      (paint '(eldoc-highlight-function-argument) 'accent
             :weight 'bold :background (color 'wash))
      ;; Info has hand-aligned indexes, examples and menu columns.
      (paint '(info-node info-header-node) 'fg :weight 'medium :slant 'normal)
      (paint '(info-header-xref info-xref info-menu-star custom-link)
             'accent :underline nil)
      (paint '(info-xref-visited) 'fn :underline nil)
      (paint '(Info-quoted) 'key :slant 'normal)
      (paint '(info-index-match) 'fg :background (color 'wash) :weight 'bold)

      ;; Flat, quiet controls.  Do not draw over the field text, change
      ;; delimiters, or add padding that would move the insertion point.
      (ui '(custom-variable-tag custom-face-tag) 'fg 135 'medium :underline nil)
      (ui '(custom-documentation) 'muted 130 'normal)
      (ui '(custom-state custom-comment-tag) 'muted 120 'normal)
      (ui '(custom-visibility custom-variable-button) 'accent 120 'medium
          :box nil :underline nil)
      (ui '(custom-button custom-button-unraised) 'accent 125 'medium
          :background (color 'wash) :box nil :underline nil)
      (ui '(custom-button-mouse) 'accent 125 'medium
          :background (color 'wash) :box nil :underline t)
      (ui '(custom-button-pressed custom-button-pressed-unraised) 'bg 125 'medium
          :background (color 'accent) :box nil :underline nil)
      (paint '(widget-documentation) 'muted)
      (paint '(widget-button) 'accent :weight 'medium :box nil)
      (paint '(widget-button-pressed) 'bg :background (color 'accent) :box nil)
      (paint '(widget-inactive widget-unselected) 'quiet :weight 'normal)
      (paint '(widget-field widget-single-line-field) 'fg
             :background (color 'active) :box nil :underline (color 'line))
      (paint '(custom-comment) 'muted :background (color 'sub))
      (paint '(custom-saved custom-set) 'good :weight 'medium)
      (paint '(custom-themed) 'key)
      (paint '(custom-modified custom-changed) 'num :weight 'medium)
      (paint '(custom-rogue custom-invalid custom-variable-obsolete)
             'bad :weight 'medium)

      ;; Match the install/delete marks without affecting tabulated-list's
      ;; sorting, button properties or alignment of the version column.
      (paint '(package-name) 'accent :underline nil :weight 'medium)
      (paint '(package-description) 'fg)
      (paint '(package-status-installed package-status-new) 'good :weight 'medium)
      (paint '(package-status-from-source package-status-external) 'fn)
      (paint '(package-status-built-in package-status-dependency
               package-status-available) 'muted)
      (paint '(package-status-held package-status-disabled
               package-status-obsolete package-status-avail-obso) 'num)
      (paint '(package-status-unsigned package-status-incompat) 'bad)
      (paint '(package-mark-install-line) 'good :background (color 'add) :extend t)
      (paint '(package-mark-delete-line) 'bad :background (color 'del) :extend t))
    specs))

(defvar bezel-reference--enabled nil)
(defvar-local bezel-reference--decorations nil)
(defvar-local bezel-reference--keys nil)
(defvar help-mode--current-data)

(defun bezel-reference--clear ()
  "Remove only the accents owned by this view."
  (mapc #'delete-overlay bezel-reference--decorations)
  (setq bezel-reference--decorations nil))

(defun bezel-reference--mark (start end face)
  (when (< start end)
    (let ((overlay (make-overlay start end)))
      (overlay-put overlay 'face face)
      (overlay-put overlay 'evaporate t)
      (push overlay bezel-reference--decorations))))

(defun bezel-reference--caption (start end)
  "Keep source and implementation links distinct from the caption."
  (while (< start end)
    (let ((next (next-single-char-property-change start 'button nil end)))
      (bezel-reference--mark
       start next (if (get-char-property start 'button)
                      `(:family ,bezel-sans-family :height 125)
                    'bezel-reference-caption))
      (setq start next))))

(defun bezel-reference--help ()
  "Refresh the short introduction when Help replaces its contents.
Use GNU's symbol metadata to avoid guessing at headings in tables, mode
listings, command output or arbitrary user documentation."
  (bezel-reference--clear)
  (when-let* ((symbol (plist-get (bound-and-true-p help-mode--current-data) :symbol))
              ((symbolp symbol))
              (name (regexp-quote (symbol-name symbol))))
    (save-match-data
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (let ((end (line-end-position)))
            (when (re-search-forward (concat "\\(?:^\\|[[:space:]]\\)\\(" name
                                             "\\)\\(?:[[:space:]]\\|$\\)") end t)
              (bezel-reference--mark (match-beginning 1) (match-end 1)
                                      'bezel-reference-title)
              (bezel-reference--caption (match-end 1) end)
              ;; Never refont the body.  Aligned forms, examples and key
              ;; tables must retain the user's fixed-pitch text metrics.
              (when (and (not (eq (plist-get help-mode--current-data :type) 'variable))
                         (re-search-forward (concat "^(" name "\\(?:[ )]\\)")
                                            (line-end-position 12) t))
                (bezel-reference--mark (line-beginning-position)
                                        (min (point-max) (1+ (line-end-position)))
                                        'bezel-reference-signature)
                (forward-line 2)
                (when (looking-at "Inferred type: ")
                  (bezel-reference--mark (point) (line-end-position)
                                          'bezel-reference-caption))))))))))

(defun bezel-reference--reset ()
  (remove-hook 'temp-buffer-window-show-hook #'bezel-reference--help t)
  (remove-hook 'change-major-mode-hook #'bezel-reference--reset t)
  (bezel-reference--clear)
  (when bezel-reference--keys
    (face-remap-remove-relative bezel-reference--keys)
    (setq bezel-reference--keys nil)))

(defun bezel-reference--sync ()
  "Follow the global styling pass for new or existing Help buffers."
  (cond
   ((and bezel-reference--enabled (eq major-mode 'help-mode))
    (unless bezel-reference--keys
      (setq bezel-reference--keys
            (face-remap-add-relative 'help-key-binding :weight 'medium :box nil))
      (add-hook 'change-major-mode-hook #'bezel-reference--reset nil t)
      (add-hook 'temp-buffer-window-show-hook #'bezel-reference--help 90 t))
    (bezel-reference--help))
   (bezel-reference--keys (bezel-reference--reset))))

(defun bezel-reference--install (on)
  "Set ON for the upcoming global buffer sync, or nil for teardown."
  (setq bezel-reference--enabled on))

(provide 'bezel-reference)
;;; bezel-reference.el ends here

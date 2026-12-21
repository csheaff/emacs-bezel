;;; bezel-writing.el --- Compact documents and task text  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'bezel-palette)

(defvar bezel-compact-mode)

;; Named faces let both font-lock and Org Modern follow a palette switch,
;; even when the text was fontified before the switch.
(defface bezel-writing-open '((t :inherit error)) "An open item." :group 'faces)
(defface bezel-writing-active '((t :inherit link)) "Work underway." :group 'faces)
(defface bezel-writing-waiting '((t :inherit warning)) "Work on hold." :group 'faces)
(defface bezel-writing-done '((t :inherit success)) "Finished work." :group 'faces)
(defface bezel-writing-idea '((t :inherit font-lock-keyword-face)) "Planning." :group 'faces)
(defface bezel-writing-canceled '((t :inherit shadow :strike-through t))
  "Canceled work." :group 'faces)

(defconst bezel-writing--statuses
  '(("TODO" . bezel-writing-open) ("FIXME" . bezel-writing-open)
    ("NEXT" . bezel-writing-active) ("INPROGRESS" . bezel-writing-active)
    ("IN-PROGRESS" . bezel-writing-active) ("RESEARCH" . bezel-writing-active)
    ("REVIEW" . bezel-writing-active) ("WAITING" . bezel-writing-waiting)
    ("DONE" . bezel-writing-done) ("IMPLEMENTED" . bezel-writing-done)
    ("DEBUG" . bezel-writing-idea) ("IDEA" . bezel-writing-idea)
    ("PLANNING" . bezel-writing-idea) ("CANCELLED" . bezel-writing-canceled)
    ("CANCELED" . bezel-writing-canceled)))

(defconst bezel-writing--headings
  '((185 org-document-title)
    (170 org-level-1 markdown-modern-heading-1 markdown-header-face-1)
    (155 org-level-2 markdown-modern-heading-2 markdown-header-face-2)
    (145 org-level-3 markdown-modern-heading-3 markdown-header-face-3)
    (135 org-level-4 markdown-modern-heading-4 markdown-header-face-4)
    (130 org-level-5 org-level-6 org-level-7 org-level-8
         markdown-modern-heading-5 markdown-modern-heading-6
         markdown-header-face-5 markdown-header-face-6)))

(defun bezel-writing--faces (dark)
  "Return face specifications for documents in the DARK or light palette."
  (let (specs)
    (cl-labels
        ((color (role) (nth (if dark 2 1) (assq role bezel--colors)))
         (style (faces &rest attrs)
           (dolist (face (ensure-list faces))
             (push (list face (list (list t attrs))) specs))))
      (dolist (entry bezel-writing--headings)
        (style (cdr entry) :family bezel-sans-family :height (car entry)
               :foreground (color 'fg) :weight 'semi-bold :underline nil :overline nil))
      (pcase-dolist (`(,role . ,faces)
                     '((bad bezel-writing-open) (fn bezel-writing-active)
                       (num bezel-writing-waiting org-priority org-modern-priority)
                       (good bezel-writing-done org-done org-modern-done)
                       (key bezel-writing-idea) (accent org-todo org-modern-todo)))
        (style faces :foreground (color role) :weight 'semi-bold
               :box nil :inverse-video nil))
      (style 'bezel-writing-canceled :foreground (color 'muted) :strike-through t)
      (style '(org-modern-label org-modern-tag org-tag)
             :family bezel-sans-family :height 115 :width 'normal
             :foreground (color 'muted) :weight 'medium :box nil)
      (style '(org-indent org-hide) :foreground (color 'bg))
      (style '(org-link markdown-modern-link markdown-link-face)
             :foreground (color 'accent) :underline t)
      (style '(org-checkbox markdown-modern-task-unchecked markdown-modern-list-number
               markdown-modern-list-bullet) :foreground (color 'accent))
      (style 'markdown-modern-task-checked :foreground (color 'good))
      (style 'markdown-modern-task-done-text :foreground (color 'muted) :strike-through t)
      (style '(org-block markdown-code-face markdown-modern-code-block)
             :inherit 'fixed-pitch :background (color 'sub) :extend t)
      (style '(org-code org-verbatim markdown-inline-code-face markdown-modern-inline-code)
             :inherit 'fixed-pitch :foreground (color 'key))
      (style '(org-table markdown-table-face markdown-modern-table markdown-modern-table-cell)
             :inherit 'fixed-pitch :foreground (color 'fg))
      (style 'markdown-modern-table-header :inherit 'markdown-modern-table :weight 'semi-bold)
      (style 'markdown-modern-table-border :inherit 'fixed-pitch :foreground (color 'quiet))
      (style '(org-modern-block-name org-block-begin-line org-block-end-line
               org-special-keyword org-meta-line markdown-modern-code-block-language
               markdown-modern-link-url markdown-modern-delimiter markdown-markup-face)
             :foreground (color 'muted) :height 115 :slant 'normal)
      (style '(org-quote markdown-modern-blockquote markdown-blockquote-face)
             :foreground (color 'muted) :slant 'italic)
      (style 'markdown-modern-hr :foreground (color 'line))
      (style 'org-agenda-structure :family bezel-sans-family :height 155
             :weight 'semi-bold :foreground (color 'fg))
      (style '(org-agenda-date org-agenda-date-weekend org-agenda-date-today)
             :family bezel-sans-family :height 135 :weight 'medium
             :foreground (color 'accent)))
    specs))

(defvar-local bezel-writing--cookies nil)
(defvar-local bezel-writing--saved nil)

(defun bezel-writing--local (name value)
  "Set NAME to VALUE here once, preserving the original binding."
  (unless (or (assq name bezel-writing--saved) (equal value (symbol-value name)))
    (push (list name (local-variable-p name) (symbol-value name) value)
          bezel-writing--saved)
    (set (make-local-variable name) value)))

(defun bezel-writing--remap (face &rest attrs)
  "Remember only our relative change to FACE with ATTRS."
  (push (apply #'face-remap-add-relative face attrs) bezel-writing--cookies))

(defun bezel-writing--prose ()
  "Keep Olivetti, source reveal, folding and Mixed Pitch in charge of layout."
  (bezel-writing--remap 'default :family bezel-sans-family :height 135)
  (bezel-writing--local 'line-spacing 1)
  ;; The user's custom-set-faces takes precedence over an overlay theme.
  (when (derived-mode-p 'org-mode)
    (dolist (entry bezel-writing--headings)
      (let ((face (cadr entry)))
        (bezel-writing--remap face :family bezel-sans-family :height (car entry)
                               :weight 'semi-bold
                               :foreground (nth (if (bezel-palette-dark-p) 2 1)
                                                (assq 'fg bezel--colors))))))
  ;; Specify metrics only. Native source fontification still supplies color.
  (dolist (face (append '(line-number line-number-current-line)
                        (cond
                         ((derived-mode-p 'org-mode)
                          '(org-table org-block org-code org-verbatim org-formula
                            org-indent org-hide org-property-value org-checkbox))
                         ((derived-mode-p 'markdown-modern-mode 'markdown-mode)
                          '(markdown-table-face markdown-code-face markdown-pre-face
                            markdown-inline-code-face markdown-modern-inline-code
                            markdown-modern-code-block markdown-modern-table
                            markdown-modern-table-header markdown-modern-table-cell
                            markdown-modern-table-border)))))
    (when (facep face)
      (bezel-writing--remap face :family bezel-mono-family :height 120))))

(defun bezel-writing--sync ()
  "Refresh document typography and local keyword colors in this buffer."
  (let ((before bezel-writing--saved))
    (mapc #'face-remap-remove-relative bezel-writing--cookies)
    (setq bezel-writing--cookies nil)
    (if (bound-and-true-p bezel-compact-mode)
        (progn
          ;; Many special-purpose modes derive from text-mode, including
          ;; dashboards. Only make plain text and document buffers proportional.
          (when (or (eq major-mode 'text-mode)
                    (derived-mode-p 'org-mode 'markdown-mode 'markdown-modern-mode))
            (bezel-writing--prose))
          ;; Agenda rows cache concrete face properties independently of
          ;; font-lock. Keep their own keyword definitions and theme by face.
          (when (derived-mode-p 'org-mode)
            (when (boundp 'org-todo-keyword-faces)
              (bezel-writing--local 'org-todo-keyword-faces
                                     (append bezel-writing--statuses org-todo-keyword-faces)))
            (when (boundp 'org-priority-faces)
              (bezel-writing--local 'org-priority-faces
                                     (append '((?A . bezel-writing-open)
                                               (?B . bezel-writing-waiting)
                                               (?C . bezel-writing-done))
                                             org-priority-faces)))
            (when (boundp 'org-modern-todo-faces)
              (bezel-writing--local 'org-modern-todo-faces
                                     (append bezel-writing--statuses org-modern-todo-faces)))
            (when (boundp 'org-modern-table-vertical)
              (bezel-writing--local 'org-modern-table-vertical 1)))
          (when (and (bound-and-true-p hl-todo-mode) (boundp 'hl-todo-keyword-faces))
            ;; Keep the exact keywords and regular expressions the user chose.
            (bezel-writing--local
             'hl-todo-keyword-faces
             (mapcar (lambda (pair) (or (assoc (car pair) bezel-writing--statuses) pair))
                     hl-todo-keyword-faces))))
      (pcase-dolist (`(,name ,local ,old ,ours) bezel-writing--saved)
        (when (and (local-variable-p name) (eq (symbol-value name) ours))
          (if local (set name old) (kill-local-variable name))))
      (setq bezel-writing--saved nil))
    (when (and font-lock-mode (not (eq before bezel-writing--saved)))
      (font-lock-flush))))

(defun bezel-writing--install (on)
  "Add or remove optional package hooks according to ON."
  (dolist (hook '(org-modern-mode-hook hl-todo-mode-hook))
    (if on (add-hook hook #'bezel-writing--sync 90)
      (remove-hook hook #'bezel-writing--sync))))

(provide 'bezel-writing)
;;; bezel-writing.el ends here

;;; bezel-completion.el --- Compact minibuffer and completion views  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'bezel-chrome)

(defvar vertico--metadata)
(defvar vertico--candidates-ov)

(defun bezel-completion--faces (dark)
  "Return completion faces for the current DARK or light desktop theme.
These also apply to completion packages loaded after the global mode."
  (let (specs)
    (cl-labels
        ((color (role) (nth (if dark 2 1) (assq role bezel--colors)))
         (style (faces &rest attrs)
           (dolist (face (ensure-list faces))
             (push (list face (list (list t attrs))) specs))))
      (style 'minibuffer-prompt :family bezel-sans-family :height 130
             :weight 'semi-bold :foreground (color 'accent) :box nil :underline nil)
      (style 'minibuffer-nonselected :foreground (color 'muted))
      (style '(vertico-current completions-highlight)
             :inherit nil :background (color 'wash) :extend t
             :box nil :underline nil :overline nil)
      (style 'vertico-mouse :inherit nil :background (color 'active))
      (style '(vertico-group-title completions-group-title)
             :family bezel-sans-family :height 120 :weight 'medium
             :slant 'normal :foreground (color 'muted) :box nil)
      (style '(vertico-group-separator completions-group-separator)
             :inherit nil :foreground (color 'line) :strike-through t)
      (style '(completions-annotations marginalia-documentation consult-help)
             :family bezel-sans-family :height 120 :weight 'normal
             :slant 'normal :foreground (color 'muted))
      (style '(marginalia-key consult-key)
             :height 115 :weight 'medium :foreground (color 'accent) :inherit nil :box nil)
      ;; Keep the original cell grid for line numbers, permissions and sizes.
      (style '(marginalia-size marginalia-number marginalia-mode marginalia-date
               marginalia-type marginalia-file-name marginalia-file-owner
               marginalia-file-priv-no marginalia-file-priv-read
               marginalia-file-priv-write marginalia-file-priv-exec
               consult-line-number consult-line-number-prefix vertico-multiline)
             :foreground (color 'muted) :weight 'normal :slant 'normal)
      (style '(consult-file consult-buffer all-the-icons-completion-dir-face)
             :foreground (color 'fn))
      (style '(consult-async-running consult-narrow-indicator marginalia-modified)
             :foreground (color 'num) :weight 'medium)
      (style '(consult-async-finished marginalia-on) :foreground (color 'good))
      (style 'consult-async-failed :foreground (color 'bad))
      (style 'consult-preview-line :background (color 'active) :extend t)
      (style '(consult-preview-match consult-highlight-match)
             :foreground (color 'accent) :background (color 'wash) :weight 'semi-bold)
      ;; Keep individual query terms distinguishable in both palettes.
      (pcase-dolist (`(,role . ,faces)
                     '((accent orderless-match-face-0 completions-common-part)
                       (fn orderless-match-face-1 completions-first-difference)
                       (str orderless-match-face-2)
                       (key orderless-match-face-3)))
        (style faces :inherit nil :weight 'semi-bold :foreground (color role)
               :underline nil :box nil)))
    specs))

(defun bezel-completion--count (text)
  "Add a search glyph to Vertico's count, retaining its own number format."
  (if (not (and (stringp text) (> (length text) 0) (bezel-chrome--svg-p)))
      text
    (let ((count (copy-sequence text)))
      (add-face-text-property
       0 (length count) (list :foreground (bezel-chrome--color 'muted)
                              :height 110 :weight 'medium) t count)
      (concat
       (propertize " " 'display
                   (bezel-chrome--image
                    21 15
                    (format (concat "<g stroke='%s' stroke-width='1.45' fill='none'>"
                                    "<circle cx='9' cy='6.5' r='4.5'/>"
                                    "<path d='M12.5 10l3.1 3.1' stroke-linecap='round'/></g>")
                            (bezel-chrome--color 'accent))))
       count))))

(defun bezel-completion--file-icon (original cand category)
  "Classify files in Vertico by name alone, including on remote hosts."
  (if (not (and (memq category '(file project-file)) (stringp cand)
                (bound-and-true-p vertico--candidates-ov) (bezel-chrome--svg-p)))
      (funcall original cand category)
    (let* ((name (downcase cand))
           (type (cond ((string-suffix-p "/" name) '(folder fn))
                       ((cl-some (lambda (ext) (string-suffix-p ext name))
                                 '(".el" ".js" ".ts" ".py" ".rs" ".go" ".sh" ".json" ".css" "makefile"))
                        '(code key))
                       ((cl-some (lambda (ext) (string-suffix-p ext name)) '(".md" ".org" ".txt"))
                        '(notes str))
                       (t '(file muted)))))
      (propertize " " 'display
                  (bezel-chrome--image
                   19 13 (concat "<g transform='scale(.82)'>"
                                 (bezel-chrome--icon (car type) 0 0
                                                      (bezel-chrome--color (cadr type)))
                                 "</g>"))))))

(defun bezel-completion--row (line)
  "Return a decorated copy of the final Vertico LINE.
All changes stay in the display string.  In particular, keep icons, group
transforms, highlights, mouse targets and the candidate value intact."
  (if (not (and (stringp line) (string-suffix-p "\n" line) (bezel-chrome--svg-p)))
      line
    (let* ((selected (memq 'vertico-current
                           (ensure-list (get-text-property (1- (length line)) 'face line))))
           (gutter (copy-sequence " "))
           (category (cdr (assq 'category (cdr-safe (bound-and-true-p vertico--metadata))))))
      ;; The same inset on every row keeps the title still during navigation.
      (dolist (property '(keymap local-map mouse-face pointer help-echo vertico-mouse--index))
        (when-let* ((value (get-text-property 0 property line)))
          (put-text-property 0 1 property value gutter)))
      (when selected (put-text-property 0 1 'face 'vertico-current gutter))
      (put-text-property
       0 1 'display
       (if selected
           (bezel-chrome--image
            13 13 (format "<rect x='3' y='1' width='3' height='11' rx='1.5' fill='%s'/>"
                          (bezel-chrome--color 'accent)))
         '(space :width (13)))
       gutter)
      (let* ((row (concat gutter line))
             (end (1- (length row)))
             (gap (text-property-any 0 end 'marginalia--align t row)))
        ;; Marginalia pads its annotations to a common column count.  Keep
        ;; its aligned tab stop even for short proportional descriptions.
        ;; Consult search output and source completions keep the text grid.
        (when (memq category '(command file project-file buffer project-buffer
                               bookmark multi-category theme package minor-mode))
          (add-face-text-property 1 (or gap end)
                                  (list :family bezel-sans-family :height 120) t row))
        (when (and selected (eq category 'command))
          ;; Keep shortcut faces from punching holes in the selection fill.
          (add-face-text-property 1 (or gap end) 'vertico-current nil row))
        row))))

(defun bezel-completion--install (on)
  "Toggle display filters according to ON without requiring Vertico."
  (if on (advice-add 'all-the-icons-completion-get-icon :around #'bezel-completion--file-icon)
    (advice-remove 'all-the-icons-completion-get-icon #'bezel-completion--file-icon))
  (pcase-dolist (`(,function ,filter)
                 '((vertico--format-count bezel-completion--count)
                   (vertico--format-candidate bezel-completion--row)))
    (if on (advice-add function :filter-return filter)
      (advice-remove function filter))))

(provide 'bezel-completion)
;;; bezel-completion.el ends here

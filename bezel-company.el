;;; bezel-company.el --- Compact suggestions at point  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'bezel-chrome)
(defvar company-box-icons-alist)
(defvar bezel-company--icons nil)
(defvar bezel-company--cache nil)

(defun bezel-company--faces (dark)
  "Style Company and its child-frame frontend, retaining their code metrics."
  (let (specs)
    (cl-labels
        ((color (role) (nth (if dark 2 1) (assq role bezel--colors)))
         (style (faces &rest attrs)
           (dolist (face (ensure-list faces))
             (push (list face (list (list t attrs))) specs))))
      (style 'company-tooltip :foreground (color 'fg) :background (color 'sub)
             :box nil :inherit nil :weight 'normal)
      ;; Company Box reuses these Company faces via aliases.
      (style 'company-tooltip-selection :background (color 'wash) :foreground (color 'accent)
             :weight 'medium :extend t :inverse-video nil :box nil)
      (style 'company-tooltip-mouse :background (color 'active) :extend t)
      (style '(company-tooltip-common company-tooltip-common-selection)
             :foreground (color 'accent) :weight 'semi-bold :underline nil)
      (style '(company-tooltip-annotation company-tooltip-annotation-selection
               company-preview company-tooltip-quick-access)
             :foreground (color 'muted) :slant 'normal)
      (style '(company-tooltip-quick-access-selection company-preview-common)
             :foreground (color 'accent) :weight 'medium)
      (style '(company-tooltip-search company-tooltip-search-selection company-preview-search)
             :foreground (color 'accent) :underline t :weight 'semi-bold :inherit nil)
      (style 'company-tooltip-scrollbar-track :background (color 'bar))
      (style 'company-tooltip-scrollbar-thumb :background (color 'quiet))
      (style 'child-frame-border :background (if dark "#52596d" "#c3c7d3")))
    specs))

(defconst bezel-company--marks
  '((Function fn "M5 2.5 1.5 6 5 9.5 M8 2.5 11.5 6 8 9.5")
    (Method fn "M4 1.5C1.5 4 1.5 8 4 10.5M9 1.5c2.5 2.5 2.5 6.5 0 9")
    (Variable key "M2 5.5 4.5 10 7 2 9.5 6.5 11 4")
    (Module str "M1.5 2.5h10v7h-10zM5 2.5v7")
    (File muted "M3 1.5h4.5l3 3v6h-7.5zM7 2v3h3")
    (Folder num "M1 2h4l1.5 2H12v6H1z"))
  "Compact outlines for frequent kinds. Other kinds use the original icons.")

(defun bezel-company--table (icons dark)
  "Return the editor's ICONS with small outlines for the current palette."
  (append
   (mapcar
    (lambda (item)
      (let ((color (nth (if dark 2 1) (assq (cadr item) bezel--colors))))
        (cons (car item)
              (bezel-chrome--image
               13 12 (format (concat "<path transform='translate(0 1) scale(.83)'"
                                     " stroke='%s' fill='none' stroke-width='1.45'"
                                     " stroke-linecap='round' stroke-linejoin='round' d='%s'/>")
                             color (caddr item))))))
    bezel-company--marks)
   icons))

(defun bezel-company--icon (original candidate)
  "Let Company Box choose the kind and keep its original targets and alignment."
  (if (and (eq (bound-and-true-p company-box-icons-alist) 'company-box-icons-images)
           (bezel-chrome--svg-p))
      (let ((original-icons (symbol-value company-box-icons-alist))
            (dark (bezel-palette-dark-p)))
        (unless (and (eq original-icons (car bezel-company--cache))
                     (eq dark (cadr bezel-company--cache)))
          (setq bezel-company--cache
                (list original-icons dark (bezel-company--table original-icons dark))))
        (let ((bezel-company--icons (caddr bezel-company--cache))
              (company-box-icons-alist 'bezel-company--icons))
          (funcall original candidate)))
    (funcall original candidate)))

(defun bezel-company--install (on)
  (setq bezel-company--cache nil)
  (if on (advice-add 'company-box--add-icon :around #'bezel-company--icon)
    (advice-remove 'company-box--add-icon #'bezel-company--icon)))

(provide 'bezel-company)
;;; bezel-company.el ends here

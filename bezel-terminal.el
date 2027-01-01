;;; bezel-terminal.el --- Compact Ghostel colours  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'bezel-palette)

;; Ghostel reads the foreground of each face for BOTH SGR text and fills.
;; Keep black and white ordered, even in light mode. Separate cyan from
;; green so Git's hunk headings and added lines are easy to distinguish.
(defconst bezel-terminal--ansi
  '((ghostel-color-black          "#202636" "#10131b")
    (ghostel-color-red            "#b33749" "#f28c9a")
    (ghostel-color-green          "#147252" "#75d4ac")
    (ghostel-color-yellow         "#886012" "#e6bf77")
    (ghostel-color-blue           "#325da9" "#89b5f7")
    (ghostel-color-magenta        "#8448a3" "#cb9ced")
    (ghostel-color-cyan           "#12687e" "#76cadc")
    (ghostel-color-white          "#dee3eb" "#d2d9e6")
    (ghostel-color-bright-black   "#636e83" "#949fb5")
    (ghostel-color-bright-red     "#c52947" "#ffabb3")
    (ghostel-color-bright-green   "#007950" "#99e9c1")
    (ghostel-color-bright-yellow  "#9c5606" "#ffda8e")
    (ghostel-color-bright-blue    "#1a55c9" "#abcfff")
    (ghostel-color-bright-magenta "#9435bf" "#e6baff")
    (ghostel-color-bright-cyan    "#007489" "#99e4ef")
    (ghostel-color-bright-white   "#ffffff" "#f7f9ff"))
  "Ghostel's sixteen indexed faces, then light and dark RGB values.")

(defun bezel-terminal--faces (dark)
  "Return terminal face specs for the compact theme's DARK or light variant.
Ghostel synchronizes existing terminals on theme changes. Keep the font,
cell dimensions, application cursor requests and true-colour output intact."
  (let ((column (if dark 2 1)))
    (append
     `((ghostel-default ((t (:foreground ,(nth column (assq 'term bezel--colors))
                            :background ,(nth column (assq 'bg bezel--colors))))))
       (ghostel-bold ((t (:weight semi-bold)))))
     (mapcar (lambda (entry)
               `(,(car entry) ((t (:foreground ,(nth column entry))))))
             bezel-terminal--ansi))))

(provide 'bezel-terminal)
;;; bezel-terminal.el ends here

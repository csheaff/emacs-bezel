;;; bezel-menus-test.el --- Menu layout without a server or input events -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'bezel-menus)
(defvar transient--buffer)
(defvar transient-align-variable-pitch)
(defvar transient-force-fixed-pitch)
(defvar which-key--buffer)

(defmacro bezel-test--with-menu-display (&rest body)
  (declare (indent 0))
  `(cl-letf (((symbol-function 'bezel-chrome--svg-p) (lambda () t))
             ((symbol-function 'frame-char-width) (lambda (&rest _) 7))
             ((symbol-function 'string-pixel-width) (lambda (s &rest _) (* 6 (string-width s))))
             ((symbol-function 'bezel-chrome--image)
              (lambda (w h content) (list 'image :width w :height h :data content))))
     ,@body))

(ert-deftest bezel-menus-transient-retains-buttons-and-raw-columns ()
  (bezel-test--with-menu-display
    (with-temp-buffer
      (let ((transient--buffer (current-buffer))
            (transient-align-variable-pitch nil)
            (transient-force-fixed-pitch nil)
            (map (make-sparse-keymap)))
        (insert (propertize "Work" 'face 'transient-heading) "                   "
                (propertize "Review" 'face 'transient-heading) "\n"
                (propertize (concat " " (propertize "RET" 'face 'transient-key-exit)
                                    " Agent's terminal")
                            'keymap map 'button-data 'open) "  "
                (propertize (concat " " (propertize "D" 'face 'transient-key-exit) " Diff")
                            'keymap map 'button-data 'review) "\n")
        (let ((raw (buffer-string)) (initial (point)) (foreign (make-overlay 1 2)))
          (dotimes (_ 2)
            (bezel-menus--transient t)
            (should (equal-including-properties raw (buffer-string)))
            (should (= initial (point)))
            (should (eq (get-char-property 33 'keymap) map))
            (should (eq (get-char-property 33 'button-data) 'open))
            (should (eq (get-char-property 40 'button-data) 'open))
            (should (eq (get-char-property 55 'button-data) 'review))
            (should (eq (car (get-char-property 33 'display)) 'image))
            (should (equal (get-char-property 52 'display) '(space :align-to (161))))
            (should (equal (get-char-property 5 'display) (get-char-property 52 'display))))
          (bezel-menus--reset)
          (should-not bezel-menus--cookies)
          (should (equal (overlays-in 1 (point-max)) (list foreign)))
          (should (equal-including-properties raw (buffer-string))))))))

(ert-deftest bezel-menus-which-key-keeps-grid-and-foreign-display ()
  (bezel-test--with-menu-display
    (with-temp-buffer
      (let ((which-key--buffer (current-buffer)))
        (insert (propertize "RET" 'face 'which-key-key-face)
                (propertize " → " 'face 'which-key-separator-face)
                "open  " (propertize "r" 'face 'which-key-key-face 'display "R")
                (propertize " → " 'face 'which-key-separator-face) "rename")
        (let ((raw (buffer-string)))
          (bezel-menus--which-key)
          (let ((image (get-char-property 1 'display)))
            (should (equal (plist-get (cdr image) :width) 28))
            (should (string-match-p ">RET<" (plist-get (cdr image) :data))))
          (should-not (get-char-property 5 'display))
          (should (equal (get-char-property 13 'display) "R"))
          (should (equal-including-properties raw (buffer-string)))
          (bezel-menus--reset)
          (should-not (get-char-property 1 'display))
          (should (equal (get-char-property 13 'display) "R")))))))

(ert-deftest bezel-menus-preserve-semantic-key-distinctions ()
  (dolist (dark '(t nil))
    (let* ((specs (bezel-menus--faces dark))
           (roles '(transient-key-noop transient-key-exit transient-key-stay
                    transient-key-return transient-key-recurse transient-key-stack))
           (colors (mapcar (lambda (role)
                             (plist-get (cadar (cadr (assq role specs))) :foreground))
                           roles)))
      (should-not (memq nil colors))
      (should (= (length roles) (length (delete-dups colors)))))))

;;; bezel-menus-test.el ends here

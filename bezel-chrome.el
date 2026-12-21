;;; bezel-chrome.el --- Compact window controls  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'cl-lib)
(require 'tab-line)
(require 'bezel-palette)
(defvar bezel-compact-mode)
(defvar css/xfk-mode-indicator)
(defvar vc-mode)
(defvar ghostel--term-cols)
(defvar ghostel--term-rows)

;; All measurements are logical pixels. Text, tabs, keymaps and help
;; remain on the string when a graphical frame can show the SVG.
(defvar bezel-chrome--images (make-hash-table :test #'equal))

(defun bezel-chrome--svg-p ()
  "Test the frame currently being rendered, including mixed GUI/TTY sessions."
  (and (display-graphic-p) (image-type-available-p 'svg)))

(defun bezel-chrome--color (role)
  (let ((dark (bezel-palette-dark-p)))
    (pcase role
      ('surface (if dark "#393f50" "#ffffff"))
      ('panel (if dark "#292e3a" "#f9fafc"))
      ('command (if dark "#393452" "#e9e5ff"))
      ('insert (if dark "#1d3934" "#ddf4e9"))
      (_ (nth (if dark 2 1) (assq role bezel--colors))))))

(defun bezel-chrome--image (width height contents)
  "Return a reusable vector display, with a bounded cache for changing names."
  (let ((key (list width height contents)))
    (or (gethash key bezel-chrome--images)
        (progn
          (when (> (hash-table-count bezel-chrome--images) 192)
            (clrhash bezel-chrome--images))
          (puthash key
                   (create-image
                    (format "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>%s</svg>"
                            width height contents)
                    'svg t :scale 1 :ascent 'center)
                   bezel-chrome--images)))))

(defun bezel-chrome--escape (text)
  (string-replace ">" "&gt;" (string-replace "<" "&lt;" (string-replace "&" "&amp;" text))))

(defun bezel-chrome--text (text x y size color &optional weight anchor)
  (format (concat "<text x='%s' y='%s' text-anchor='%s' font-family='%s'"
                  " font-size='%s' font-weight='%s' fill='%s'>%s</text>")
          x y (or anchor "start") (bezel--svg-font-family)
          size (or weight 400) color (bezel-chrome--escape text)))

(defconst bezel-chrome--paths
  '((file . "M3.5 1.5h5.8l3.2 3.3v9.7h-9z M9 1.8V5h3.2 M6 8h4 M6 10.7h3")
    (edit . "M2 13.8l1-4 8.2-8.1 3.1 3.1-8.2 8.1z M9.6 3.3l3.1 3.1")
    (lock . "M4.5 7V5.1a3.5 3.5 0 0 1 7 0V7 M3.4 7h9.2q.9 0 .9.9v5.3q0 .9-.9.9H3.4q-.9 0-.9-.9V7.9q0-.9.9-.9 M8 10v1.5")
    (open . "M6 3.5H3.5Q2 3.5 2 5v7q0 1.5 1.5 1.5h7q1.5 0 1.5-1.5V10M7 9l6.5-6.5M8.5 2.5h5v5")
    (plus . "M8 2.5v11M2.5 8h11")
    (next . "M3 2.5l5 5 5-5M3 8.5l5 5 5-5")
    (merge . "M4 5v6M4 5c0 4 8 1 8 6M4 1.5a1.75 1.75 0 1 1 0 3.5 1.75 1.75 0 1 1 0-3.5M4 11a1.75 1.75 0 1 1 0 3.5 1.75 1.75 0 1 1 0-3.5M12 11a1.75 1.75 0 1 1 0 3.5 1.75 1.75 0 1 1 0-3.5")
    (details . "M3 2.5h10q1.5 0 1.5 1.5v8q0 1.5-1.5 1.5H3Q1.5 13.5 1.5 12V4Q1.5 2.5 3 2.5z M10 2.5v11")
    (changes . "M6 2h7v9H6z M3 5v9h7 M8 5h3 M8 8h2")
    (diff . "M4 1.8h8q1.4 0 1.4 1.4v9.6q0 1.4-1.4 1.4H4q-1.4 0-1.4-1.4V3.2Q2.6 1.8 4 1.8z M5.9 6.1h4.2 M8 4v4.2 M5.9 11.1h4.2")
    (test . "M6 2h4 M7 2v4l-4 6q-.7 1.5 1 1.5h8q1.7 0 1-1.5L9 6V2 M5.5 9h5")
    (reply . "M4 2.5h8q2 0 2 2v5q0 2-2 2H7l-3.5 2.4v-2.4q-1.5 0-1.5-2v-5q0-2 2-2z M5 6h6 M5 8.5h4")
    (person . "M8 2a2.75 2.75 0 1 1-.01 0 M2.8 13.5c0-5 10.4-5 10.4 0z")
    (expand . "M5.5 6 9 9.5 12.5 6")
    (collapse . "M6.5 4.5 10 8 6.5 11.5")
    (code . "M5 4 1.7 8 5 12 M11 4l3.3 4-3.3 4 M9.4 2.5l-2.8 11")
    (notes . "M3 1.8h10v12.4H3z M6 5h4 M6 8h4 M6 11h2")
    (folder . "M1.6 4q0-1.1 1.1-1.1H6l1.5 1.7h5.8q1.1 0 1.1 1.1v6.5q0 1-1.1 1H2.7q-1.1 0-1.1-1z")
    (shell . "M2.5 3.5 7 8l-4.5 4.5 M8.5 12.5h5")
    (branch . "M4.5 5v6 M4.5 10C5 7 11.5 10 11.5 6 M4.5 1.5a1.7 1.7 0 1 1-.01 0 M4.5 11a1.7 1.7 0 1 1-.01 0 M11.5 2.6a1.7 1.7 0 1 1-.01 0")
    (sidebar . "M3 2.5h10q1.5 0 1.5 1.5v8q0 1.5-1.5 1.5H3Q1.5 13.5 1.5 12V4Q1.5 2.5 3 2.5z M6 2.5v11 M3.5 5h.6 M3.5 7h.6")
    (focus . "M2 6V2h4 M10 2h4v4 M14 10v4h-4 M6 14H2v-4")
    (sliders . "M1.6 5h3.1 M8.2 5h6.2 M1.6 11h6.2 M11.3 11h3.1 M6.4 3.3a1.7 1.7 0 1 1-.01 0 M9.6 9.3a1.7 1.7 0 1 1-.01 0")
    (menu . "M2.4 4.5h11.2 M2.4 8h11.2 M2.4 11.5h11.2")
    (tasks . "M1.5 4 3 5.5l2.5-3 M8 4.5h6 M1.5 11 3 12.5l2.5-3 M8 11.5h6")
    (clock . "M8 2.5a5.5 5.5 0 1 1-.01 0 M8 5v3l2 1.5")
    (close . "M5 5l6 6 M5 11l6-6")
    (check . "M2.5 8l3.6 3.6 7.4-7.4")
    (density . "M2 3h12 M2 6.4h12 M2 9.8h12 M2 13.2h12")
    (moon . "M13.8 10.3A6.3 6.3 0 0 1 5.8 2a6.3 6.3 0 1 0 8 8.3Z")
    (sun . "M8 4.7A3.3 3.3 0 1 1 7.99 4.7 M8 1v1 M8 14v1 M1 8h1 M14 8h1 M3 3l.8.8 M12.2 12.2l.8.8 M3 13l.8-.8 M12.2 3.8l.8-.8")
    (help . "M8 1.6A6.4 6.4 0 1 1 7.99 1.6 M6 6a2 2 0 1 1 3 1.7Q8 8.3 8 9 M8 11.4v.1")))

(defun bezel-chrome--icon (name x y color)
  (format "<path transform='translate(%s %s)' d='%s' fill='none' stroke='%s' stroke-width='1.35' stroke-linecap='round' stroke-linejoin='round'/>"
          x y (alist-get name bezel-chrome--paths) color))

(defun bezel-chrome--symbol (name &optional width)
  (let ((w (or width 23)))
    (bezel-chrome--image w 16 (bezel-chrome--icon name (/ (- w 16) 2.0) 0
                                                    (bezel-chrome--color 'muted)))))

(defun bezel-chrome--action (command key &optional header)
  "Give a hint and its label the same command as the displayed key."
  (let ((map (make-sparse-keymap)))
    (define-key map (if header [header-line mouse-1] [mouse-1])
                (lambda (event)
                  (interactive "e")
                  (let ((window (posn-window (event-start event))))
                    (when (window-live-p window)
                      (select-window window)
                      (call-interactively command)))))
    (list (if header 'local-map 'keymap) map 'pointer 'hand 'mouse-face 'highlight
          'help-echo (concat "Click or press " key))))

(defun bezel-chrome--kind (tab)
  (with-current-buffer tab
    (cond ((derived-mode-p 'ghostel-mode 'term-mode 'vterm-mode 'eat-mode) 'shell)
          ((derived-mode-p 'magit-mode) 'branch)
          ((derived-mode-p 'roost-dashboard-mode) 'tasks)
          ((bound-and-true-p roost-reading-mode) 'reply)
          ((derived-mode-p 'org-mode 'markdown-mode) 'notes)
          ((derived-mode-p 'dired-mode) 'folder)
          ((derived-mode-p 'prog-mode) 'code)
          (t 'file))))

(defun bezel-chrome--tab (label)
  "Draw the two targets of LABEL separately, keeping Emacs's original maps."
  (let* ((n (if (stringp label) (length label) 0))
         (tab (and (> n 0) (get-text-property 0 'tab label)))
         (split (and (buffer-live-p tab)
                     (next-single-property-change 0 'keymap label))))
    ;; Only the stock select + close pair is ours to style. Pane selectors,
    ;; grouped tabs and status images can have their own click targets.
    (when (and split (eq (get-text-property 0 'keymap label) tab-line-tab-map)
               (eq (get-text-property split 'keymap label) tab-line-tab-close-map)
               (not (next-single-property-change split 'keymap label))
               (not (text-property-not-all 0 split 'display nil label))
               (bezel-chrome--svg-p))
      (let* ((active (get-text-property 0 'selected label))
             (name (string-trim (string-replace "%%" "%" (substring-no-properties label 0 split))))
             (text (pcase name ("*scratch*" "Scratch") ("*roost*" "Roost")
                          ((guard (and (with-current-buffer tab (derived-mode-p 'ghostel-mode))
                                       (string-prefix-p "*" name)
                                       (string-suffix-p " shell*" name)))
                           (substring name 1 -1))
                          (_ name)))
             (width (string-pixel-width
                     (propertize text 'face (list :family bezel-sans-family :height 120))))
             (body (+ 33 width))
             (color (bezel-chrome--color (if active 'fg 'muted)))
             (accent (bezel-chrome--color (if active 'accent 'muted)))
             (fill (if active (bezel-chrome--color 'surface) "none"))
             (dirty (and (bound-and-true-p tab-line-close-modified-button-show)
                         (fboundp 'tab-line-tab-modified-p)
                         (tab-line-tab-modified-p tab t))))
        (setq label (copy-sequence label))
        (put-text-property 0 split 'display
          (bezel-chrome--image body 20
            (concat (format "<rect width='%d' height='20' rx='5.5' fill='%s'/>" (+ body 21) fill)
                    (bezel-chrome--icon (bezel-chrome--kind tab) 7 2 accent)
                    (bezel-chrome--text text 27 14.1 12 color (if active 500 400)))) label)
        (put-text-property split n 'display
          (bezel-chrome--image 21 20
            (concat (format "<rect x='-7' width='28' height='20' rx='5.5' fill='%s'/>" fill)
                    (if dirty
                        (format "<circle cx='9' cy='10' r='3.3' fill='%s'/>" (bezel-chrome--color 'num))
                      (bezel-chrome--icon 'close 1 2 (bezel-chrome--color 'muted))))) label)
        (when (not (equal text name)) (put-text-property 0 split 'help-echo name label))))
    label))

(defun bezel-chrome--state ()
  "Show the configured Xah Fly Keys state in the active window."
  (when (mode-line-window-selected-p)
    (let* ((ins (bound-and-true-p xah-fly-insert-state-p))
           (title (if ins "INS" "CMD"))
           (width (if ins 33 40))
           (icon (bezel-chrome--image width 16
                   (concat (format "<rect width='%d' height='16' rx='4' fill='%s'/>"
                                   width (bezel-chrome--color (if ins 'insert 'command)))
                           (bezel-chrome--text title (/ width 2.0) 11.8 10.5
                                                (bezel-chrome--color (if ins 'good 'accent))
                                                600 "middle")))))
      (concat (propertize title 'display icon 'help-echo (if ins "Insert mode" "Command mode")) " "))))

(defun bezel-chrome--vc ()
  "Use a dot for edited files. Preserve unusual states, tooltips and maps."
  (when (and (boundp 'vc-mode) vc-mode)
    (if (not (and (stringp vc-mode) (string-prefix-p " Git" vc-mode))) vc-mode
      (let* ((value (copy-sequence vc-mode))
             (state (and (> (length value) 4) (aref value 4)))
             (icon (if (eq state ?:)
                       (bezel-chrome--image 28 16
                         (concat (bezel-chrome--icon 'branch 1 0 (bezel-chrome--color 'muted))
                                 (format "<circle cx='21' cy='8' r='2.5' fill='%s'/>"
                                         (bezel-chrome--color 'num))))
                     (bezel-chrome--symbol 'branch 19))))
        (put-text-property 1 (if (memq state '(?: ?-)) 5 4) 'display icon value)
        (add-face-text-property 1 (length value) '(:slant normal :weight normal) nil value)
        value))))

(defun bezel-chrome--grid ()
  (when (and (derived-mode-p 'ghostel-mode) (>= (window-total-width) 70)
             (bound-and-true-p ghostel--term-cols) (bound-and-true-p ghostel--term-rows))
    (propertize (format "   %d × %d" ghostel--term-cols ghostel--term-rows)
                'face 'shadow 'help-echo "Terminal columns × rows")))

(defun bezel-chrome--button (original text help command)
  (let ((button (funcall original text help command))
        (icon (pcase command ('dired-sidebar-toggle-sidebar 'sidebar)
                            ('delete-other-windows 'focus) ('bezel-desktop-menu 'menu))))
    (when (and icon (stringp button) (bezel-chrome--svg-p))
      (setq button (copy-sequence button))
      (put-text-property 0 (length button) 'display (bezel-chrome--symbol icon) button))
    button))

(defun bezel-chrome--minions (format)
  (if (not (and (proper-list-p format) (bezel-chrome--svg-p))) format
    (mapcar (lambda (item)
              (if (and (eq (car-safe item) :propertize) (proper-list-p item)
                       (eq (cadr item) 'minions-mode-line-lighter)
                       (not (plist-member (cddr item) 'display)))
                  (append item (list 'display (bezel-chrome--symbol 'sliders 22)))
                item)) format)))

(defun bezel-chrome--menu-button ()
  (when (and (mode-line-window-selected-p) (bezel-chrome--svg-p)
             (fboundp 'css/mode-line-button) (commandp 'bezel-desktop-menu))
    (css/mode-line-button " Menu " "Desktop menu" 'bezel-desktop-menu)))

(defvar-local bezel-chrome--saved nil)
(defvar-local bezel-chrome--inactive nil)
(defun bezel-chrome--field (source label &optional image)
  "Use SOURCE's own mouse actions, help and hover across LABEL."
  (let ((field (apply #'propertize label (text-properties-at 0 source))))
    (add-face-text-property 0 (length field) '(:inherit shadow :height 110) nil field)
    (when image (put-text-property 0 (length field) 'display image field))
    field))

(defun bezel-chrome--encoding ()
  "Expand common coding and line ending mnemonics on the stock mode line.
Keep the input method and unfamiliar coding systems in their native form."
  (if (not (and (bezel-chrome--svg-p) (not current-input-method)
                (proper-list-p mode-line-mule-info)
                (equal (nth 2 mode-line-mule-info) "%z")
                (equal (nth 3 mode-line-mule-info) '(:eval (mode-line-eol-desc)))
                (= (length mode-line-mule-info) 4)))
      mode-line-mule-info
    (let* ((coding buffer-file-coding-system)
           (name (pcase (and coding (coding-system-base coding))
                   ('utf-8 "UTF-8") ('utf-8-with-signature "UTF-8 BOM")
                   ((or 'prefer-utf-8 'undecided) "Auto") ('no-conversion "Raw")))
           (eol (pcase (and coding (coding-system-eol-type coding))
                  (0 "LF") (1 "CRLF") (2 "CR"))))
      (if (not (and name eol)) mode-line-mule-info
        (concat (bezel-chrome--field (nth 2 mode-line-mule-info) (concat " " name " "))
                (bezel-chrome--field (mode-line-eol-desc) (concat " " eol " ")))))))

(defun bezel-chrome--file-state ()
  "Keep independent, fixed-width targets for read-only and modified state."
  (if (not (and (bezel-chrome--svg-p) (equal mode-line-modified '("%1*" "%1+"))))
      mode-line-modified
    (let ((changed (buffer-modified-p)))
      (concat
       (bezel-chrome--field (car mode-line-modified)
                            (if buffer-read-only "Read only" "Writable")
                            (bezel-chrome--symbol (if buffer-read-only 'lock 'edit) 20))
       (bezel-chrome--field
        (cadr mode-line-modified) (if changed "Modified" "Unmodified")
        (bezel-chrome--image
         16 16 (if changed
                   (format "<circle cx='8' cy='8' r='3.6' fill='%s'/>"
                           (bezel-chrome--color 'num))
                 (format "<circle cx='8' cy='8' r='3' fill='none' stroke='%s' stroke-width='1.1'/>"
                         (bezel-chrome--color 'muted)))))))))

(defun bezel-chrome--directory ()
  "Keep the directory tooltip and call out remote files in plain language."
  (if (not (and (bezel-chrome--svg-p) (equal mode-line-remote '("%1@"))
                (stringp default-directory)))
      mode-line-remote
    (bezel-chrome--field (car mode-line-remote)
                         (if (file-remote-p default-directory) " Remote  " "  "))))

(defconst bezel-chrome--stock-slots
  '(((:eval (bezel-chrome--encoding)) . mode-line-mule-info)
    ((:eval (bezel-chrome--file-state)) . mode-line-modified)
    ((:eval (bezel-chrome--directory)) . mode-line-remote)))

(defun bezel-chrome--use-slots (slots &optional menu)
  "Substitute SLOTS, saving enough state to undo each change separately."
  (let ((format (append (mapcar (lambda (item) (or (car (rassoc item slots)) item))
                                mode-line-format)
                        (when menu (list menu)))))
    (setq bezel-chrome--saved
          (list (local-variable-p 'mode-line-format) mode-line-format
                (copy-sequence format) slots menu))
    (setq-local mode-line-format format)))

(defun bezel-chrome--mode-line ()
  "Adapt the configured mode line, leaving package-specific formats alone."
  ;; The profile gives inactive windows a four-pixel custom box.  A local
  ;; remap avoids a height jump at focus changes and preserves the user face.
  (when bezel-chrome--inactive
    (face-remap-remove-relative bezel-chrome--inactive)
    (setq bezel-chrome--inactive nil))
  (when (and bezel-compact-mode mode-line-format
             (bound-and-true-p css/xfk-mode-indicator)
             (or bezel-chrome--saved
                 (and (proper-list-p mode-line-format)
                      (memq css/xfk-mode-indicator mode-line-format)))
             (bezel-chrome--svg-p))
    (setq bezel-chrome--inactive
          (face-remap-add-relative 'mode-line-inactive
                                   :box (list :line-width 2 :color (bezel-chrome--color 'bar)))))
  (cond
   ((and bezel-compact-mode (not bezel-chrome--saved)
         (bound-and-true-p css/xfk-mode-indicator) (proper-list-p mode-line-format)
         (memq css/xfk-mode-indicator mode-line-format) (bezel-chrome--svg-p))
    (let* ((slots (list (cons '(:eval (if (bezel-chrome--svg-p)
                                         (bezel-chrome--state) css/xfk-mode-indicator))
                              css/xfk-mode-indicator)
                        (cons '("" css/mode-line-modified
                                (:eval (when (bezel-chrome--svg-p) (bezel-chrome--grid))))
                              'css/mode-line-modified)
                        (cons '(:eval (if (bezel-chrome--svg-p) (bezel-chrome--vc)
                                        (bound-and-true-p vc-mode)))
                              '(vc-mode vc-mode))))
           (menu '("" (:eval (bezel-chrome--menu-button)) " ")))
      (bezel-chrome--use-slots slots menu)))
   ((and bezel-compact-mode (not bezel-chrome--saved)
         mode-line-format (bezel-chrome--svg-p)
         (eq mode-line-format (cadr (car (get 'mode-line-format 'standard-value)))))
    (bezel-chrome--use-slots bezel-chrome--stock-slots))
   ((and (not bezel-compact-mode) bezel-chrome--saved)
    (pcase-let ((`(,local ,original ,installed ,slots ,menu) bezel-chrome--saved))
      (cond
       ((equal mode-line-format installed)
        (if local (setq-local mode-line-format original)
          (kill-local-variable 'mode-line-format)))
       ;; If another mode extended the line, undo just our substitutions.
       ;; If it replaced the entire format, leave that replacement alone.
       ((and (proper-list-p mode-line-format)
             (cl-some (lambda (item) (or (and menu (equal menu item)) (assoc item slots))) mode-line-format))
        (setq-local mode-line-format
                    (cl-loop for item in mode-line-format
                             unless (and menu (equal item menu))
                             collect (or (cdr (assoc item slots)) item))))))
    (setq bezel-chrome--saved nil))))

(defun bezel-chrome--install (on)
  ;; Emacs defers advice on unloaded Minions until the original is defined.
  (pcase-dolist (`(,function ,where ,callback)
                 '((tab-line-tab-name-format-default :filter-return bezel-chrome--tab)
                   (css/mode-line-button :around bezel-chrome--button)
                   (minions--mode-line-minor-modes :filter-return bezel-chrome--minions)))
    (if on (advice-add function where callback) (advice-remove function callback)))
  (clrhash bezel-chrome--images))
(provide 'bezel-chrome)
;;; bezel-chrome.el ends here

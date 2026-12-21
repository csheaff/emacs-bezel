;;; bezel-actions.el --- Roost dashboard actions -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-sidebar)
(declare-function roost--dashboard-header "roost" ())
(defvar roost-dashboard-mode-map)
(defvar bezel-dashboard-read-only nil
  "Restrict dashboard buttons to navigation in a read-only view.")

;; COMMAND, original caption, visible caption and line icon. The actual
;; shortcut and native dispatch button always come from the running copy.
(defconst bezel-dashboard--commands
  '((roost-open-task "open" "Open" open)
    (roost-dispatch "all commands" "All commands" menu)
    (roost-new-task "new" "New task" plus)
    (roost-next-waiting "next waiting" "Next waiting" next)
    (roost-shell "shell" "Shell" shell)
    (roost-review "review" "Review" diff)
    (roost-merge-retire "merge" "Merge" merge)
    (roost-task-info "details" "Details" details)
    (roost-read-conversation "conversation" "Conversation" reply)))

(defun bezel-dashboard--items (header)
  "Read the real hints in HEADER. Keep unfamiliar or remapped headers intact."
  (let ((fields (split-string (string-trim header) " · ")) items)
    (catch 'unsupported
      (when (and (eq (key-binding "V") 'roost-read-conversation)
                 (not (string-match-p " conversation" header)))
        (setq fields (append fields (list "V conversation"))))
      (dolist (field fields)
        (unless (string-match "\\`\\([^ ]+\\) \\(.+\\)\\'" field)
          (throw 'unsupported nil))
        (let* ((key (match-string-no-properties 1 field))
               (caption (match-string-no-properties 2 field))
               (binding (and (or (equal key "RET") (= (length key) 1)) (kbd key)))
               (command (and binding (lookup-key roost-dashboard-mode-map binding)))
               (spec (assq command bezel-dashboard--commands)))
          (unless (and spec (equal caption (nth 1 spec)) (commandp command)
                       (eq (key-binding binding) command))
            (throw 'unsupported nil))
          (push (list field key command (nth 2 spec) (nth 3 spec)) items)))
      (nreverse items))))

(defun bezel-dashboard--dimensions (item layout)
  "Return label area, shortcut area and trailing gap for ITEM in LAYOUT."
  (pcase-let ((`(,_ ,key ,command ,label ,_) item))
    (list (if (eq layout 'icons) 26
            (+ (if (eq layout 'full) 32 13)
               (bezel-sidebar--measure label 115 'medium)))
          (if (equal key "RET") 32 19)
          (let ((group-end (memq command '(roost-dispatch roost-next-waiting roost-merge-retire))))
            (if (eq layout 'icons) (if group-end 6 3) (if group-end 11 4))))))

(defun bezel-dashboard--layout (items width)
  "Try the full bar first, then text and shortcuts, then icons and shortcuts."
  (cl-loop for layout in '(full text icons)
           for sizes = (mapcar (lambda (item) (bezel-dashboard--dimensions item layout)) items)
           when (<= (+ 8 (cl-loop for ((split key gap) . rest) on sizes
                                  sum (+ split key (if rest gap 0)))) width)
           return (cons layout sizes)))

(defun bezel-dashboard--button (item layout size)
  "Paint an action and its shortcut over one continuous header-line target."
  (pcase-let* ((`(,field ,key ,command ,label ,icon) item)
               (`(,split ,key-width ,_) size)
               (width (+ split key-width))
               (h (if bezel-compact-roomier-tasks 20 18))
               (mid (/ h 2.0))
               (primary (eq command 'roost-open-task))
               (ink (bezel-chrome--color (if primary 'accent 'fg)))
               (hint (bezel-chrome--color (if primary 'accent 'muted)))
               (bg (if primary (bezel-chrome--color 'wash)
                     (if (bezel-palette-dark-p) "#2c323f" "#e6eaf1")))
               (case-fold-search nil)
               (key-offset (cond ((equal key "RET") 3.5)
                                 ((string-match-p "[acemnorsuvwxz]" key) 3) (t 4)))
               (image
                (bezel-chrome--image
                 width h
                 (concat
                  (format "<rect width='%d' height='%d' rx='4.5' fill='%s'/>" width h bg)
                  (unless (eq layout 'text)
                    (bezel-chrome--icon icon 5 (- mid 8) hint))
                  (unless (eq layout 'icons)
                    (bezel-chrome--text label (/ (+ split (if (eq layout 'full) 18 0)) 2.0)
                                         (+ mid (if (string-match-p "[gjpqy]" label) 3 4))
                                         11.5 ink 500 "middle"))
                  (format "<path d='M%d 4v%d' stroke='%s' stroke-opacity='.3' stroke-width='.7'/>"
                          split (- h 8) hint)
                  (bezel-chrome--text key (+ split (/ key-width 2.0)) (+ mid key-offset)
                                       (if (equal key "RET") 10 11) hint 600 "middle"))))
               (text (copy-sequence field))
               (end (length text)))
    (remove-text-properties 0 end '(face nil font-lock-face nil) text)
    (unless (get-text-property 0 'local-map text)
      (add-text-properties 0 end (bezel-chrome--action command key t) text)
      (put-text-property 0 end 'help-echo (format "%s  (%s)" label key) text))
    (add-text-properties 0 end (list 'display image 'bezel-dashboard-command command) text)
    text))

(defun bezel-dashboard--header (width)
  "Rebuild from Roost's commands on resize. Fall back to its own hints."
  (roost--dashboard-header)
  (when-let* (((stringp header-line-format))
              (items (bezel-dashboard--items header-line-format))
              (items (if bezel-dashboard-read-only
                         (seq-filter (lambda (item)
                                       (memq (nth 2 item) '(roost-open-task roost-next-waiting roost-task-info)))
                                     items)
                       items))
              (plan (bezel-dashboard--layout items width)))
    (let ((parts (list (propertize " " 'display '(space :width (8))))))
      (cl-loop for (item . rest) on items for size in (cdr plan) do
               (push (bezel-dashboard--button item (car plan) size) parts)
               (when rest
                 (push (propertize " · " 'display `(space :width (,(nth 2 size)))) parts)))
      (when (and bezel-dashboard-read-only (> width 640))
        (push (propertize "    Read-only snapshot" 'face
                          (list :family bezel-sans-family :height 115
                                :foreground (bezel-chrome--color 'muted))) parts))
      (setq header-line-format (apply #'concat (nreverse parts))))))

(provide 'bezel-actions)
;;; bezel-actions.el ends here

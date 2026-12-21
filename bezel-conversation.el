;;; bezel-conversation.el --- Roost transcript typography -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later
(require 'bezel-panel)
(require 'cl-lib)
(declare-function shr-tag-div "shr" (dom))
(declare-function shr-tag-code "shr" (dom))
(declare-function shr-tag-pre "shr" (dom))
(declare-function dom-attr "dom" (node attribute))
(defvar bezel-compact-mode)
(defvar shr-external-rendering-functions)
(defvar roost--tasks)
(defvar roost--reading)
(defvar roost-reading-mode-map)
(defvar-local bezel-conversation--saved nil
  "Reader settings as (NAME LOCAL ORIGINAL INSTALLED), or (NAME) after edits.
Entries are immutable because cloned readers can share the list.")
(defvar-local bezel-conversation--overlays nil)
(defvar-local bezel-conversation--marked nil)
(defvar-local bezel-conversation--ranges nil)
(defconst bezel-conversation--properties
  '(bezel-conversation-part bezel-conversation-start bezel-conversation-code))

(defun bezel-conversation--capture (renderer dom role)
  "Retain ROLE from the Roost HTML element across SHR's line filling."
  (let ((start (point)))
    (funcall renderer dom)
    (when (and role (< start (point)))
      ;; SHR can split the range at each line break. Only its first
      ;; visible character owns the icon, including after a reflow.
      (let ((end (point)))
        (put-text-property start end 'bezel-conversation-part role)
        (save-excursion
          (goto-char start)
          (skip-chars-forward " \t\n" end)
          (when (< (point) end)
            (put-text-property (point) (1+ (point)) 'bezel-conversation-start role)))))))

(defun bezel-conversation--div (dom)
  (bezel-conversation--capture #'shr-tag-div dom
    (pcase (dom-attr dom 'class) ("you" 'you) ("reply" 'reply))))

(defun bezel-conversation--code (dom)
  (let ((start (point)))
    (shr-tag-code dom)
    (put-text-property start (point) 'bezel-conversation-code 'inline)))

(defun bezel-conversation--pre (dom)
  (let ((start (point)))
    (shr-tag-pre dom)
    (put-text-property start (point) 'bezel-conversation-code 'block)))

(defun bezel-conversation--overlay (start end &rest properties)
  (let ((ov (make-overlay start end)))
    (while properties (overlay-put ov (pop properties) (pop properties)))
    (push ov bezel-conversation--overlays)))

(defun bezel-conversation--speaker (role)
  "Only use the speaker name when the source element identifies it."
  (let* ((you (eq role 'you))
         (task (and (hash-table-p (bound-and-true-p roost--tasks))
                    (bound-and-true-p roost--reading)
                    (gethash roost--reading roost--tasks)))
         (agent (alist-get 'agent task))
         (name (cond (you "You") ((equal agent "codex") "Codex")
                     ((equal agent "claude") "Claude") (t "Agent")))
         (color (bezel-chrome--color (if you 'accent 'good))))
    (bezel-chrome--image
     89 16 (concat (bezel-chrome--icon (if you 'person 'reply) 3 -1.5 color)
                   (bezel-chrome--text name 24 10.5 12 color 500)))))

(defun bezel-conversation--actions ()
  "Expose Roost's own reader commands beside the existing title."
  (mapconcat
   (lambda (pair)
     (let ((key (car pair)))
       (apply #'propertize
              (concat (propertize key 'display (bezel-panel--key key nil)) " " (cdr pair))
              'face (list :family bezel-sans-family :height 120 :weight 'normal
                          :foreground (bezel-chrome--color 'muted) :underline nil)
              (bezel-chrome--action (lookup-key roost-reading-mode-map key) key))))
   '(("g" . "Refresh") ("V" . "Back") ("?" . "Commands"))
   (propertize " " 'display '(space :width (14)))))

(defun bezel-conversation--runs (property fn)
  (let ((pos (point-min)) (max (point-max)))
    (while (setq pos (text-property-not-all pos max property nil))
      (let ((end (next-single-property-change pos property nil max)))
        (funcall fn pos end (get-text-property pos property))
        (setq pos end)))))

(defun bezel-conversation--turn (a b role)
  (save-excursion
    (goto-char a)
    (skip-chars-forward " \t\n" b)
    (when (< (point) b)
      (let ((start (point))
            (inset (propertize " " 'display '(space :width (89))))
            (label (propertize " " 'display (bezel-conversation--speaker role))))
        (bezel-conversation--overlay
         start b 'face (append (list :family bezel-sans-family :height 135)
                               (when (eq role 'you) '(:weight medium))))
        (while (< (point) b)
          (let ((end (min (line-end-position) b)))
            (when (and (not (eolp)) (not (eq (get-text-property (point) 'bezel-conversation-code) 'block)))
              (bezel-conversation--overlay
               (point) end 'line-prefix
               (concat (if (get-text-property (point) 'bezel-conversation-start) label inset)
                       (get-text-property (point) 'line-prefix))
               'wrap-prefix (concat inset (get-text-property (point) 'wrap-prefix)))))
          (forward-line 1))))))

(defun bezel-conversation--fixed (a b kind)
  (let ((block (eq kind 'block)))
    (bezel-conversation--overlay
     a b 'priority 3
     'face (list :family bezel-mono-family :height 120 :weight 'normal
                 :foreground (bezel-chrome--color (if block 'fg 'fn))))
    (when block
      (let ((prefix
             (concat (propertize " " 'display '(space :width (89)))
                     (propertize " " 'display
                                 (bezel-chrome--image
                                  13 16 (format "<rect width='2' height='16' fill='%s'/>"
                                                (bezel-chrome--color 'accent)))))))
        (bezel-conversation--overlay a b 'line-prefix prefix 'wrap-prefix prefix)))))

(defun bezel-conversation--layout ()
  "Set the reader defaults once, leaving later local changes alone."
  (pcase-dolist (`(,name ,value) '((display-line-numbers nil) (line-spacing 1)
                                  (word-wrap t) (truncate-lines nil) (cursor-type (bar . 2))))
    (unless (assq name bezel-conversation--saved)
      (push (list name (local-variable-p name) (symbol-value name) value)
            bezel-conversation--saved)
      (set (make-local-variable name) value))))

(defun bezel-conversation--owned-p (entry)
  (and (cdr entry) (local-variable-p (car entry))
       (eq (symbol-value (car entry)) (nth 3 entry))))

(defun bezel-conversation--restore (entry)
  (if (nth 1 entry)
      (set (make-local-variable (car entry)) (nth 2 entry))
    (kill-local-variable (car entry))))

(defun bezel-conversation--reset (&optional restyling)
  "Remove decorations and release settings still owned by this reader.
When RESTYLING, remember which settings the user has taken over."
  (dolist (ov bezel-conversation--overlays)
    (when (eq (overlay-buffer ov) (current-buffer)) (delete-overlay ov)))
  (setq bezel-conversation--overlays nil)
  (let (edits)
    (dolist (entry bezel-conversation--saved)
      (cond ((bezel-conversation--owned-p entry) (bezel-conversation--restore entry))
            (restyling (push (list (car entry)) edits))))
    (setq bezel-conversation--saved edits)))

(defun bezel-conversation--shared-p ()
  "Return non-nil while another reader uses this text's role properties."
  (let ((base (or (buffer-base-buffer) (current-buffer))))
    (cl-some (lambda (buf)
               (and (not (eq buf (current-buffer)))
                    (eq base (or (buffer-base-buffer buf) buf))
                    (buffer-local-value 'bezel-conversation--marked buf)))
             (buffer-list))))

(defun bezel-conversation--unmark ()
  "Remove private text properties without fetching the conversation again.
Keep only offsets and role symbols for restoring an unchanged SHR page."
  (when bezel-conversation--marked
    (save-restriction
      (widen)
      (let (ranges)
        (dolist (key bezel-conversation--properties)
          (bezel-conversation--runs
           key (lambda (a b role) (push (list a b key role) ranges))))
        (when ranges
          ;; Indirect readers share text.  Each keeps its own ranges for
          ;; reactivation, and the last reader removes the shared marks.
          (unless (bezel-conversation--shared-p)
            (with-silent-modifications
              (remove-list-of-text-properties (point-min) (point-max)
                                              bezel-conversation--properties)))
          (setq bezel-conversation--ranges (cons (buffer-chars-modified-tick) ranges)))))
    (setq bezel-conversation--marked nil)))

(defun bezel-conversation--leave ()
  "Clear decorations and semantic marks before leaving this reader."
  (remove-hook 'change-major-mode-hook #'bezel-conversation--leave t)
  (bezel-conversation--reset)
  (bezel-conversation--unmark))

(defun bezel-conversation--restore-ranges ()
  (when bezel-conversation--ranges
    (when (= (car bezel-conversation--ranges) (buffer-chars-modified-tick))
      (save-restriction
        (widen)
        (with-silent-modifications
          (dolist (range (cdr bezel-conversation--ranges))
            (apply #'put-text-property range))))
      (setq bezel-conversation--marked t))
    (setq bezel-conversation--ranges nil)))

(defun bezel-conversation--style (&rest _)
  "Rebuild presentation from role metadata without changing the transcript."
  (when (or bezel-conversation--saved (bound-and-true-p roost-reading-mode))
    (bezel-conversation--reset (and (bound-and-true-p bezel-compact-mode)
                                    (bound-and-true-p roost-reading-mode)))
    (when (and (bound-and-true-p bezel-compact-mode)
               (bound-and-true-p roost-reading-mode)
               (eq major-mode 'special-mode))
      (bezel-conversation--restore-ranges)
      (when bezel-conversation--marked
        (add-hook 'change-major-mode-hook #'bezel-conversation--leave nil t)))
    (when (and bezel-conversation--marked (bound-and-true-p bezel-compact-mode)
               (bound-and-true-p roost-reading-mode)
               (eq major-mode 'special-mode) (bezel-chrome--svg-p)
               (text-property-not-all (point-min) (point-max) 'bezel-conversation-part nil))
      (bezel-conversation--layout)
      (save-excursion
        (save-match-data
          (goto-char (point-min))
          (when (and (not (eolp)) (not (get-text-property (point) 'bezel-conversation-part)))
            (bezel-conversation--overlay
             (point) (line-end-position)
             'face (list :family bezel-sans-family :height 155 :weight 'semi-bold
                         :foreground (bezel-chrome--color 'fg) :underline nil)
             ;; Leave point on a narrow inset. A block cursor over an
             ;; image would put an orange box around the whole icon.
             'line-prefix (propertize " " 'display '(space :width (3)))
             'after-string
             (when (< (+ 340 (string-pixel-width (buffer-substring (point) (line-end-position))))
                      (or (bezel-panel--width) 0))
               (concat (propertize " " 'display '(space :width (32)))
                       (bezel-conversation--actions)))))
          (bezel-conversation--runs 'bezel-conversation-part #'bezel-conversation--turn)
          (bezel-conversation--runs 'bezel-conversation-code #'bezel-conversation--fixed)
          (goto-char (point-min))
          (while (re-search-forward "^\n" nil t)
            (bezel-conversation--overlay (1- (point)) (point) 'face '(:height 0.5))))))))

(defun bezel-conversation--render (original buffer key result)
  "Identify semantic spans only inside Roost's own SHR rendering call."
  (if (not (bound-and-true-p bezel-compact-mode))
      (funcall original buffer key result)
    (require 'shr)
    ;; Respect custom HTML handlers and let Roost select the native web view
    ;; on systems that have one. Never replace the user's reader backend.
    (let ((edits
           ;; Roost calls `special-mode' again on each SHR redraw.  Carry
           ;; only user edits across that reset of buffer-local variables.
           (when (buffer-live-p buffer)
             (with-current-buffer buffer
               (cl-loop for entry in bezel-conversation--saved
                        for name = (car entry)
                        unless (bezel-conversation--owned-p entry)
                        collect (list name (local-variable-p name) (symbol-value name))))))
          (shr-external-rendering-functions
           (append shr-external-rendering-functions
                   '((div . bezel-conversation--div) (code . bezel-conversation--code)
                     (pre . bezel-conversation--pre)))))
      (prog1 (funcall original buffer key result)
        (when (buffer-live-p buffer)
          (with-current-buffer buffer
            (when (and (eq major-mode 'special-mode) (bound-and-true-p roost-reading-mode))
              (dolist (entry edits)
                (bezel-conversation--restore entry)
                (unless (assq (car entry) bezel-conversation--saved)
                  (push (list (car entry)) bezel-conversation--saved)))
              (setq bezel-conversation--marked t bezel-conversation--ranges nil)
              (bezel-conversation--style))))))))

(defun bezel-conversation--install (on)
  "Follow Roost's text reader without taking over its requests or actions."
  (if on
      (advice-add 'roost--fill-reading :around #'bezel-conversation--render)
    (advice-remove 'roost--fill-reading #'bezel-conversation--render)
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (when (or bezel-conversation--saved bezel-conversation--marked)
          (bezel-conversation--leave))))))

(provide 'bezel-conversation)
;;; bezel-conversation.el ends here

;;; bezel-clone.el --- Keep styling local to a cloned buffer  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Clay Sheaff
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'cl-lib)
(require 'face-remap)

;; These are lists, except for the single handles noted below.  Avoid
;; loading optional integrations merely to check whether they own anything.
(defconst bezel-clone--remaps
  '(bezel-writing--cookies bezel-compact--cookies bezel-compact--font-cookies
    bezel-magit--cookies bezel-menus--cookies bezel-results--cookies
    bezel-chrome--inactive bezel-reference--keys))
(defconst bezel-clone--overlays
  '(bezel-reference--decorations bezel-results--headers bezel-menus--overlays
    bezel-conversation--overlays bezel-magit--decorations bezel-dashboard--focus
    bezel-dashboard--totals bezel-dashboard--selection))

(defun bezel-clone--local (name)
  (and (local-variable-p name) (boundp name) (symbol-value name)))

(defvar-local bezel-clone--source nil)

(defun bezel-clone--remember ()
  "Remember remap identity before GNU deep-copies the clone's face list."
  (when (and face-remapping-alist (cl-some #'bezel-clone--local bezel-clone--remaps))
    (setq bezel-clone--source face-remapping-alist)))

(defun bezel-clone--cookie (cookie)
  "Translate COOKIE by position, never by searching for a similar face.
An unrelated package can install an identical style on the same face."
  (let* ((face (car cookie))
         (before (assq face bezel-clone--source))
         (after (assq face face-remapping-alist))
         (index (and (consp (cdr before))
                     (cl-position (cdr cookie) (cdr before) :test #'eq))))
    (if (and index (equal before after))
        (cons face (nth index (cdr after)))
      cookie)))

(defun bezel-clone--overlay (ov)
  "Return the clone's copy of OV only when the match is unambiguous.
GNU copies the overlay itself but shares its property values.  Ordinary
`clone-buffer' does not copy overlays at all."
  (when (overlayp ov)
    (cond
     ((eq (overlay-buffer ov) (current-buffer)) ov)
     ((and (buffer-base-buffer) (overlay-buffer ov))
      (let* ((start (overlay-start ov))
             (end (overlay-end ov))
             (props (overlay-properties ov))
             (copies
              (cl-remove-if-not
               (lambda (other)
                 (and (= start (overlay-start other)) (= end (overlay-end other))
                      (let ((other-props (overlay-properties other)))
                        (and (= (length props) (length other-props))
                             (cl-every #'eq props other-props)))))
               (overlays-at start))))
        (and (null (cdr copies)) (car copies)))))))

(defun bezel-clone--finish ()
  "Rebuild private ownership handles without altering the source buffer."
  (when bezel-clone--source
    (unwind-protect
        (if (eq bezel-clone--source face-remapping-alist)
            ;; Ordinary clones share mutable list cells.  Separate those
            ;; cells but retain the identity of every individual face spec.
            (setq-local face-remapping-alist
                        (mapcar (lambda (entry)
                                  (if (proper-list-p entry) (copy-sequence entry) entry))
                                face-remapping-alist))
          (dolist (name bezel-clone--remaps)
            (when-let* ((value (bezel-clone--local name)))
              (set name (if (memq name '(bezel-reference--keys bezel-chrome--inactive))
                            (bezel-clone--cookie value)
                          (mapcar #'bezel-clone--cookie value))))))
      (kill-local-variable 'bezel-clone--source)))
  (save-restriction
    (widen)
    (dolist (name bezel-clone--overlays)
      (when-let* ((value (bezel-clone--local name)))
        (set name (if (eq name 'bezel-dashboard--selection)
                      (bezel-clone--overlay value)
                    (delq nil (mapcar #'bezel-clone--overlay value))))))))

(defun bezel-clone--install (on)
  "Track styling ownership across clone hooks when ON."
  (dolist (hook '(clone-indirect-buffer-hook clone-buffer-hook))
    (if on
        (progn
          ;; Bracket the built-in remap copy at depth zero.  Later hooks
          ;; are then free to add their own styles in the new buffer.
          (add-hook hook #'bezel-clone--remember -1)
          (add-hook hook #'bezel-clone--finish 1))
      (remove-hook hook #'bezel-clone--remember)
      (remove-hook hook #'bezel-clone--finish))))

(provide 'bezel-clone)
;;; bezel-clone.el ends here

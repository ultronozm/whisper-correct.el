;;; whisper-correct.el --- Remember recurring dictation corrections  -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Paul D. Nelson

;; Author: Paul D. Nelson <ultrono@gmail.com>
;; Maintainer: Paul D. Nelson <ultrono@gmail.com>
;; Version: 0.1
;; URL: https://github.com/ultronozm/whisper-correct.el
;; Package-Requires: ((emacs "29.1") (whisper "0.4"))
;; Keywords: convenience, multimedia

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Remember recurring mistakes made by whisper.el's dictation and
;; correct them before the text is inserted.  Enable with
;;
;;   (add-hook 'whisper-after-transcription-hook
;;             #'whisper-correct-transcription -10)
;;
;; Use `whisper-correct-add' to remember a correction, defaulting to the
;; region or the word at point, and `whisper-correct' to browse, edit or
;; remove saved corrections.  Matches are whole words or phrases,
;; ignoring case.  Corrections persist across sessions through Emacs's
;; multisession storage.

;;; Code:

(require 'cl-lib)
(require 'easymenu)
(require 'multisession)
(require 'subr-x)
(require 'tabulated-list)
(require 'thingatpt)

(define-multisession-variable whisper-correct--corrections '(("emax" . "Emacs"))
  "Saved literal corrections for Whisper transcription output."
  :package "whisper-correct" :synchronized t)

;;;###autoload
(defun whisper-correct-transcription ()
  "Correct whole words and phrases in the current Whisper output buffer.
Matching ignores case; replacements retain exactly the saved spelling.
Each occurrence is replaced once, without applying rules to its replacement."
  (when-let* ((rules (multisession-value whisper-correct--corrections)))
    (let ((case-fold-search t))
      (with-syntax-table (standard-syntax-table)
        (save-excursion
          (goto-char (point-min))
          (let ((regexp (regexp-opt (mapcar #'car rules) 'words)))
            (while (re-search-forward regexp nil t)
              (replace-match (cdr (assoc-string (match-string-no-properties 0) rules t)) t t))))))))

(defun whisper-correct--refresh (&rest _)
  "Refresh the corrections table, preserving its current row."
  (setq tabulated-list-entries
        (mapcar (lambda (rule) (list (car rule) (vector (car rule) (cdr rule))))
                (multisession-value whisper-correct--corrections)))
  (tabulated-list-print t))

(defun whisper-correct--save (rules)
  "Save RULES immediately and update the corrections table if open."
  (setf (multisession-value whisper-correct--corrections) rules)
  (when-let* ((buffer (get-buffer "*Whisper corrections*")))
    (with-current-buffer buffer (whisper-correct--refresh))))

;;;###autoload
(defun whisper-correct-add (from to)
  "Remember that Whisper's FROM should be replaced with TO.
Interactively, use the region or word at point as the initial FROM.
An existing correction for FROM is updated, ignoring case.  Save immediately;
the correction applies to future transcriptions, leaving existing text alone."
  (interactive
   (let* ((from (read-string "Whisper hears (word or phrase): "
                             (if (use-region-p)
                                 (buffer-substring-no-properties (region-beginning) (region-end))
                               (thing-at-point 'word t))))
          (old (assoc-string (string-trim from) (multisession-value whisper-correct--corrections) t)))
     (list from (read-string "Replace with: " (cdr old)))))
  (setq from (string-trim from))
  (when (string-empty-p from) (user-error "The misheard word or phrase cannot be empty"))
  (let* ((rules (multisession-value whisper-correct--corrections))
         (old (assoc-string from rules t)))
    (whisper-correct--save
     (cons (cons from to) (cl-remove old rules :test #'eq))))
  (message "Whisper correction saved: %s → %s" from to))

(defun whisper-correct-edit ()
  "Edit the replacement for the correction at point and save it."
  (interactive)
  (let* ((from (or (tabulated-list-get-id) (user-error "Put point on a correction")))
         (old (assoc-string from (multisession-value whisper-correct--corrections) t)))
    (whisper-correct-add from (read-string "Replace with: " (cdr old)))))

(defun whisper-correct-delete ()
  "Delete the correction at point and save the remaining corrections."
  (interactive)
  (let ((from (or (tabulated-list-get-id) (user-error "Put point on a correction"))))
    (whisper-correct--save
     (cl-remove from (multisession-value whisper-correct--corrections) :key #'car :test #'equal))
    (whisper-correct--refresh)
    (message "Whisper correction removed: %s" from)))

(defvar whisper-correct-list-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "a") #'whisper-correct-add)
    (define-key map (kbd "e") #'whisper-correct-edit)
    (define-key map (kbd "RET") #'whisper-correct-edit)
    (define-key map (kbd "d") #'whisper-correct-delete)
    map))

(define-derived-mode whisper-correct-list-mode tabulated-list-mode "Whisper corrections"
  "Manage automatic Whisper corrections.  Changes save immediately.
\\<whisper-correct-list-mode-map>\\[whisper-correct-add] adds a correction,
\\[whisper-correct-edit] edits its replacement, and
\\[whisper-correct-delete] removes it.
\\{whisper-correct-list-mode-map}"
  (setq tabulated-list-format [("Whisper hears" 32 t) ("Replace with" 0 t)]
        tabulated-list-sort-key '("Whisper hears" . nil)
        tabulated-list-padding 2)
  (setq-local revert-buffer-function #'whisper-correct--refresh)
  (tabulated-list-init-header))

(easy-menu-define whisper-correct-menu whisper-correct-list-mode-map
  "Saved dictation corrections."
  '("Whisper corrections"
    ["Add correction…" whisper-correct-add t]
    ["Edit replacement…" whisper-correct-edit (tabulated-list-get-id)]
    ["Delete correction" whisper-correct-delete (tabulated-list-get-id)]
    "--"
    ["Refresh" revert-buffer t]
    ["Help" describe-mode t]))

;;;###autoload
(defun whisper-correct ()
  "Show saved Whisper corrections in a table.
Use a to add, RET or e to edit, d to delete, and q to close.
Changes save automatically using Emacs's multisession storage."
  (interactive)
  (let ((buffer (get-buffer-create "*Whisper corrections*")))
    (with-current-buffer buffer
      (unless (derived-mode-p 'whisper-correct-list-mode)
        (whisper-correct-list-mode))
      (whisper-correct--refresh))
    (pop-to-buffer buffer)))

(provide 'whisper-correct)
;;; whisper-correct.el ends here

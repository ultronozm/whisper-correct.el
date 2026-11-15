;;; -*- lexical-binding: t; -*-
;;; whisper-correct-tests.el --- Dictation correction tests

;; Copyright (C) 2026  Paul D. Nelson

;; Author: Paul D. Nelson <ultrono@gmail.com>
;; Maintainer: Paul D. Nelson <ultrono@gmail.com>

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

;;; Code:

(require 'ert)
(require 'whisper-correct)
(require 'whisper)

(ert-deftest whisper-correct-use-literal-words-and-phrases-once ()
  (let ((user-init-file nil)
        (whisper-correct--corrections
         (make-multisession :package "whisper-test" :key "rules"
                           :initial-value '(("emax" . "Emacs")
                                            ("chat g p t" . "ChatGPT")
                                            ("chat g p t app" . "ChatGPT app")
                                            ("latex" . "\\LaTeX{} & text")
                                            ("Emacs" . "must not cascade")))))
    (with-temp-buffer
      (insert "emax, EMAX's emaxwell. Chat G P T app; chat g p t; latex.")
      (whisper-correct-transcription)
      (should (equal (buffer-string)
                     "Emacs, Emacs's emaxwell. ChatGPT app; ChatGPT; \\LaTeX{} & text.")))))

(ert-deftest whisper-correct-save-update-and-remove ()
  (let* ((multisession-directory (make-temp-file "whisper-corrections-test-" t))
         (user-init-file (expand-file-name "init.el" multisession-directory))
         (whisper-correct--corrections
          (make-multisession :package "whisper-test" :key "rules" :storage 'files)))
    (unwind-protect
        (progn
          (should-error (whisper-correct-add "  " "anything") :type 'user-error)
          (whisper-correct-add "emax" "Emacs")
          (whisper-correct-add "EMAX" "GNU Emacs")
          (whisper-correct-add "remove me" "")
          (let ((fresh (make-multisession :package "whisper-test" :key "rules" :storage 'files)))
            (should (equal (multisession-value fresh)
                           '(("remove me" . "") ("EMAX" . "GNU Emacs")))))
          (with-temp-buffer
            (whisper-correct-list-mode)
            (whisper-correct--refresh)
            (goto-char (point-min))
            (should (equal (tabulated-list-get-id) "EMAX"))
            (whisper-correct-delete))
          (let ((fresh (make-multisession :package "whisper-test" :key "rules" :storage 'files)))
            (should (equal (multisession-value fresh) '(("remove me" . ""))))))
      (delete-directory multisession-directory t))))

(ert-deftest whisper-correct-transform-only-new-transcription ()
  (let* ((user-init-file nil)
         (whisper-correct--corrections
          (make-multisession :package "whisper-test" :key "rules"
                            :initial-value '(("emax" . "Emacs"))))
         (target (generate-new-buffer " *whisper-correction-target*"))
         (output (generate-new-buffer " *whisper-correction-output*"))
         (whisper--stdout-buffer-name (buffer-name output))
         (whisper--marker (with-current-buffer target
                            (insert "Existing emax. ")
                            (point-marker)))
         (whisper-insert-text-at-point t)
         (whisper-return-cursor 'end)
         (whisper-after-transcription-hook '(whisper-correct-transcription))
         (whisper-after-insert-hook nil))
    (unwind-protect
        (progn
          (with-current-buffer output (insert " emax is useful. "))
          (whisper--handle-transcription-output #'whisper--pre-process-text-output)
          (with-current-buffer target
            (should (equal (buffer-string) "Existing emax. Emacs is useful."))
            (should (= (point) (point-max)))))
      (set-marker whisper--marker nil)
      (kill-buffer target)
      (kill-buffer output))))

;;; whisper-correct-tests.el ends here

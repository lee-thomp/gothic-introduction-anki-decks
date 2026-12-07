;;; Directory Local Variables            -*- no-byte-compile: t -*-
;;; For more information see (info "(emacs) Directory Variables")

((nil . ((eval . (add-hook 'before-save-hook #'delete-trailing-whitespace nil t))
         (eval . (when
                     (and buffer-file-name
                          (string-equal
                           (file-name-extension buffer-file-name)
                           "orgtbl"))
                   (require 'org)
                   (orgtbl-mode t))))))

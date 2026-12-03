(import build_deck [run-cli])
(import deck [gothic-word])

(when (= __name__ "__main__")
  (run-cli "An Introduction to the Gothic Language (Gothic script)" gothic-word))

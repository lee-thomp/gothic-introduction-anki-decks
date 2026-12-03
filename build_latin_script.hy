(import build_deck [run-cli])
(import deck [identity])

(when (= __name__ "__main__")
  (run-cli "An Introduction to the Gothic Language (Latin script)" identity))

(import argparse)
(import pathlib [Path])

(import anki_common [build-package])
(import deck [handler-for id-namespace tags-for])

(defn alphabet-handler-for [path alphabet]
  (let [handler (handler-for path)
        tags (tags-for path)]
    (fn [table name]
      (let [notes (handler table name alphabet)]
        (for [note notes]
          (.extend note.tags tags))
        notes))))

(defn run-cli [root-name alphabet]
  (let [parser (argparse.ArgumentParser
                 :description f"Build {root-name} from TSV files.")]
    (.add_argument parser "-o" "--output" :required True :type Path)
    (.add_argument parser "files" :nargs "+" :type Path)
    (setv args (.parse_args parser))
    (try
      (let [[cards decks] (build-package
                            args.files
                            args.output
                            (fn [path] (alphabet-handler-for path alphabet))
                            id-namespace
                            root-name)]
        (print f"Wrote {args.output} ({cards} cards in {decks} decks)"))
      (except [error [ValueError OSError]]
        (.error parser (str error))))))

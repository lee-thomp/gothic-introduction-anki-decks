(import argparse csv hashlib os tempfile)
(import pathlib [Path])
(import genanki)

(require hyrule [-> unless])

(defn stable-id [namespace kind name]
  "Return a stable, nonzero signed 64-bit ID in NAMESPACE."
  (let [mask (- (<< 1 63) 1)]
    (-> f"{namespace}:{kind}:{name}"
        .encode
        (hashlib.sha256)
        .digest
        (cut 0 8)
        (int.from_bytes "big")
        (& mask)
        (or 1))))

(defclass TSV []
  (defn __init__ [self path]
    (with [stream (.open (Path path) :encoding "utf-8-sig" :newline "")]
      (let [separator-line (next stream None)
            columns-line (next stream None)
            separator-line-valid? (and separator-line
                                       (.startswith separator-line "#separator:"))
            columns-line-valid? (and columns-line
                                     (.startswith columns-line "#columns:"))]
        (unless separator-line-valid?
          (raise (ValueError f"{path}: expected #separator: header")))
        (unless columns-line-valid?
          (raise (ValueError f"{path}: expected #columns: header")))
        (let [separator-name (-> separator-line
                                 (.removeprefix "#separator:")
                                 (.strip))
              separator-char (.get {"tab" "\t"
                                    "comma" ","
                                    "semicolon" ";"
                                    "pipe" "|"
                                    "space" " "
                                    "colon" ":"} separator-name None)]
          (unless separator-char
            (raise (ValueError f"{path}: invalid separator {separator-name!r}")))
          (let [columns (next (csv.reader
                                [(.removeprefix columns-line "#columns:")]
                                :delimiter separator-char))
                rows (list (csv.reader stream :delimiter separator-char))]
            (unless rows
              (raise (ValueError f"{path}: no data rows")))
            (for [[number row] (enumerate rows 3)]
              (when (!= (len row) (len columns))
                (raise
                  (ValueError f"{path}:{number}: expected {(len columns)} columns, got {(len row)}"))))
            (setv self.path path
                  self.columns columns
                  self.rows rows)))))))

(defn require-columns [table expected]
  (when (!= table.columns expected)
    (raise (ValueError f"{table.path}: expected {(', '.join expected)} columns"))))

(defn build-package [paths output handler-for namespace]
  "Build OUTPUT from project-root-relative TSV PATHS using HANDLER-FOR."
  (let [root (.resolve (Path.cwd))
        seen (set)
        decks []]
    (for [path paths]
      (setv path (Path path))
      (when (or (.is_absolute path)
                (!= path.suffix ".tsv")
                (in ".." path.parts)
                (not (.is_relative_to (.resolve path) root))
                (not (.is_relative_to path (Path "build"))))
        (raise (ValueError f"{path}: expected a project-root-relative TSV path under build/")))
      (when (in path seen)
        (raise (ValueError f"{path}: duplicate input")))
      (.add seen path)
      (let [deck-path (.relative_to path (Path "build"))
            name (.join "::" (getattr (.with_suffix deck-path "") "parts"))
            handler (handler-for deck-path)
            table (TSV path)
            current-deck (genanki.Deck (stable-id namespace "deck" name) name)]
        (for [note (handler table name)]
          (.add_note current-deck note))
        (when current-deck.notes
          (.append decks current-deck))))
    (when (not decks)
      (raise (ValueError "no cards found")))
    (setv output (Path output))
    (.mkdir output.parent :parents True :exist_ok True)
    (with [temporary (tempfile.NamedTemporaryFile
                       :dir output.parent :suffix ".apkg" :delete False)]
      (setv temporary-path (Path temporary.name)))
    (try
      (.write_to_file (genanki.Package decks) (str temporary-path))
      (os.replace temporary-path output)
      (finally
        (.unlink temporary-path :missing_ok True)))
    [(sum (gfor current-deck decks (len current-deck.notes)))
     (len decks)]))

(defn run-cli [handler-for namespace]
  "Parse build arguments and call BUILD-PACKAGE with deck-specific settings."
  (let [parser (argparse.ArgumentParser
                 :description "Build an Anki package from project-relative TSV files under build/.")]
    (.add_argument parser "-o" "--output" :required True :type Path)
    (.add_argument parser "files" :nargs "+" :type Path)
    (setv args (.parse_args parser))
    (try
      (let [[cards decks] (build-package args.files args.output handler-for namespace)]
        (print f"Wrote {args.output} ({cards} cards in {decks} decks)"))
      (except [error [ValueError OSError]]
        (.error parser (str error))))))

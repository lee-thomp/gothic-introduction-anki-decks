(import argparse csv hashlib os tempfile)
(import collections [Counter])
(import html [escape])
(import pathlib [Path])
(import genanki)

(require hyrule [-> unless])

(setv css (.read_text (Path "anki.css") :encoding "utf-8"))

(defn stable-id [kind name]
  "Return a stable, nonzero signed 64-bit ID for a model or deck."
  (let [mask (- (<< 1 63) 1)]
    (-> f"lee-thomp:lambdin-gothic:{kind}:{name}"
        .encode
        (hashlib.sha256)
        .digest
        (cut 0 8)
        (int.from_bytes "big")
        (& mask)
        (or 1))))

(defn model-id [name] (stable-id "model" name))
(defn deck-id [name] (stable-id "deck" name))

(defclass TSV []

  (defn __init__ [self path]
    (with [stream (.open (Path path) :encoding "utf-8-sig" :newline "")]
      (let [separator-line (next stream None)
            columns-line   (next stream None)
            separator-line-valid? (and separator-line
                                       (.startswith separator-line "#separator:"))
            columns-line-valid?   (and columns-line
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
                  self.rows rows)))))
    ))

(setv vocabulary-model
      (genanki.Model
        (model-id "Gothic Vocabulary") "Gothic Vocabulary"
        :fields [{"name" "Gothic"} {"name" "English"} {"name" "Notes"}]
        :templates [{"name" "Gothic to English"
                     "qfmt" "{{Gothic}}"
                     "afmt" (+ "{{FrontSide}}<hr id=\"answer\">"
                               "{{#Notes}}<div class=\"notes\">{{Notes}}</div>{{/Notes}}"
                               "<div class=\"translation\">{{English}}</div>")}]
        :css css))

(setv basic-model
      (genanki.Model
        (model-id "Gothic Translation") "Gothic Translation"
        :fields [{"name" "Front"} {"name" "Back"}]
        :templates [{"name" "Front to back"
                     "qfmt" "{{Front}}"
                     "afmt" "{{FrontSide}}<hr id=\"answer\">{{Back}}"}]
        :css css))

(setv declension-model
      (genanki.Model
        (model-id "Gothic Declension Gap") "Gothic Declension Gap"
        :fields [{"name" "Label"}
                 {"name" "QuestionTable"}
                 {"name" "AnswerTable"}]
        :templates [{"name" "Fill the gap"
                     "qfmt" "{{QuestionTable}}"
                     "afmt" "{{AnswerTable}}"}]
        :css css))

(defn require-columns [table expected]
  (when (!= table.columns expected)
    (raise (ValueError f"{table.path}: expected {(', '.join expected)} columns"))))

(defn translation-notes [table name model]
  (let [occurrences (Counter)
        notes []]
    (for [row table.rows]
      (when (or (not (get row 0)) (not (get row 1)))
        (raise (ValueError f"{table.path}: first two fields must be nonempty")))
      (let [front (get row 0)
            count (+ (.get occurrences (get row 0) 0) 1)]
        (setv (get occurrences front) count)
        (.append notes
          (genanki.Note
            :model model
            :fields (lfor value row (escape value))
            :guid (genanki.guid_for
                    "gothic-anki" name front (str count))))))
    notes))

(defn vocabulary [table name]
  (require-columns table ["Gothic" "English" "Notes"])
  (translation-notes table name vocabulary-model))

(defn preposition [table name]
  (require-columns table ["Preposition + Noun Case" "Meaning"])
  (translation-notes table name basic-model))

(defn exercise [table name]
  (require-columns table ["Gothic" "English"])
  (translation-notes table name basic-model))

(defn table-html [columns rows gap visible answer]
  (let [header (.join "" (lfor column columns f"<th>{(escape column)}</th>"))
        body []]
    (for [row rows]
      (let [cells [f"<th>{(escape (get row 0))}</th>"]]
        (for [column-number [1 2]]
          (let [form (get row column-number)
                position [(get row 0) column-number]
                value (escape form)]
            (.append cells
              (cond
                (= position gap)
                  (if answer
                    f"<td><strong>{value}</strong></td>"
                    "<td class=\"gap\">?</td>")
                (or (= form "---") (in position visible)) f"<td>{value}</td>"
                True "<td></td>"))))
        (.append body (+ "<tr>" (.join "" cells) "</tr>"))))
    (+ "<table class=\"declension\"><thead><tr>"
       header
       "</tr></thead><tbody>"
       (.join "" body)
       "</tbody></table>")))

(defn declension [table name]
  (require-columns table ["Case" "Singular" "Plural"])
  (let [cases (lfor row table.rows (get row 0))
        notes []]
    (when (or (not (all cases)) (!= (len cases) (len (set cases))))
      (raise (ValueError f"{table.path}: case names must be nonempty and unique")))
    (when (not (and (in "N" cases) (in "G" cases)))
      (raise (ValueError f"{table.path}: expected N and G cases")))
    (for [row table.rows]
      (for [column-number [1 2]]
        (let [form (get row column-number)
              case (get row 0)
              gap [case column-number]]
          (when (and form (!= form "---"))
            (let [visible (cond
                            (= gap ["N" 1]) [["G" 1] ["N" 2]]
                            (= gap ["G" 1]) [["N" 1] ["N" 2]]
                            True [["N" 1] ["G" 1]])
                  column (get table.columns column-number)
                  label f"{table.path.stem} {case} {column}"]
              (.append notes
                (genanki.Note
                  :model declension-model
                  :fields [(escape label)
                           (table-html table.columns table.rows gap visible False)
                           (table-html table.columns table.rows gap visible True)]
                  :guid (genanki.guid_for "gothic-anki" name case column))))))))
    notes))

(defn handler-for [path]
  (let [parts (list (getattr path "parts"))
        directories (cut parts 0 -1)
        stem (getattr path "stem")]
    (cond
      (= stem "Vocabulary") vocabulary
      (= stem "Prepositions") preposition
      (in "Declensions" directories) declension
      (in "Exercises" directories) exercise
      True (raise (ValueError f"{path}: no handler")))))

(defn build-package [paths output]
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
            current-deck (genanki.Deck (deck-id name) name)]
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

(defn main []
  (let [parser (argparse.ArgumentParser
                 :description "Build an Anki package from project-relative TSV files under build/.")]
    (.add_argument parser "-o" "--output" :required True :type Path)
    (.add_argument parser "files" :nargs "+" :type Path)
    (setv args (.parse_args parser))
    (try
      (let [[cards decks] (build-package args.files args.output)]
        (print f"Wrote {args.output} ({cards} cards in {decks} decks)"))
      (except [error [ValueError OSError]]
        (.error parser (str error))))))

(when (= __name__ "__main__")
  (main))

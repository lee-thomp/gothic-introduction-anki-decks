(import collections [Counter])
(import html [escape])
(import pathlib [Path])
(import genanki)

(import anki_common [stable-id require-columns run-cli])

(setv css (.read_text (Path "anki.css") :encoding "utf-8"))

(setv id-namespace "lee-thomp:lambdin-gothic")

(defn model-id [name] (stable-id id-namespace "model" name))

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

(when (= __name__ "__main__")
  (run-cli handler-for id-namespace))

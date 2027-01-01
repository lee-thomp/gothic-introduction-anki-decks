(import collections [Counter])
(import html [escape])
(import pathlib [Path])
(import re)
(import genanki)

(import anki_common [stable-id require-columns])

(setv css (.read_text (Path "anki.css") :encoding "utf-8"))

(setv id-namespace "lee-thomp:lambdin-gothic")

(defn model-id [name] (stable-id id-namespace "model" name))

(defn identity [text] text)

(setv vocabulary-categories
      {"Nouns" ["Noun" "noun"]
       "Adjectives" ["Adjective" "adjective"]
       "Verbs" ["Verb" "verb"]
       "Pronouns" ["Pronoun" "pronoun"]
       "Preposition" ["Preposition" "preposition"]
       "Other" ["Vocabulary" "other"]})

(defn vocabulary-category [path]
  (let [category (.get vocabulary-categories path.stem)]
    (when (not category)
      (raise (ValueError f"{path}: unknown vocabulary category")))
    category))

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

(setv conjugation-model
      (genanki.Model
        (model-id "Gothic Conjugation Gap") "Gothic Conjugation Gap"
        :fields [{"name" "Label"}
                 {"name" "QuestionTable"}
                 {"name" "AnswerTable"}]
        :templates [{"name" "Fill the gap"
                     "qfmt" "{{QuestionTable}}"
                     "afmt" "{{AnswerTable}}"}]
        :css css))

(defn translation-notes [table name model [alphabet identity] [gothic-back False] [prompt ""]]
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
            :fields (+ [(+ (if prompt f"<div class=\"prompt\">{(escape prompt)}:</div>" "")
                           (escape (gothic-text (get row 0) alphabet)))
                        (escape (if gothic-back
                                  (gothic-text (get row 1) alphabet)
                                  (english-text (get row 1) alphabet)))]
                       (lfor value (cut row 2 None) (escape value)))
            :guid (genanki.guid_for
                    "gothic-anki" name front (str count))))))
    notes))

(defn vocabulary [table name [alphabet identity]]
  (require-columns table ["Gothic" "English" "Notes"])
  (translation-notes table name vocabulary-model alphabet False
                     (get (vocabulary-category table.path) 0)))

(defn preposition [table name [alphabet identity]]
  (require-columns table ["Preposition + Noun Case" "Meaning"])
  (translation-notes table name basic-model alphabet))

(defn exercise [table name [alphabet identity]]
  (if (= table.columns ["Singular" "Plural"])
    (translation-notes table name basic-model alphabet True "Pluralize")
    (do
      (require-columns table ["Gothic" "English"])
      (translation-notes table name basic-model alphabet False "Translate"))))

(defn table-html [columns rows gap visible answer [alphabet identity]]
  (let [header (.join "" (lfor column columns f"<th>{(escape column)}</th>"))
        body []]
    (for [row rows]
      (let [cells [f"<th>{(escape (get row 0))}</th>"]]
        (for [column-number [1 2]]
          (let [form (get row column-number)
                position [(get row 0) column-number]
                value (escape (alphabet form))]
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

(defn declension [table name [alphabet identity]]
  (require-columns table ["Case" "Singular" "Plural"])
  (let [cases (lfor row table.rows (get row 0))
        headword (alphabet table.path.stem)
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
                  label f"{headword} {case} {column}"]
              (.append notes
                (genanki.Note
                  :model declension-model
                  :fields [(escape label)
                           (table-html table.columns table.rows gap visible False alphabet)
                           (table-html table.columns table.rows gap visible True alphabet)]
                  :guid (genanki.guid_for "gothic-anki" name case column))))))))
    notes))

(defn conjugation-table-html [columns rows gap visible answer [alphabet identity]]
  (let [header (.join "" (lfor column columns f"<th>{(escape column)}</th>"))
        body []
        mood ""]
    (for [row rows]
      (when (get row 0) (setv mood (get row 0)))
      (let [cells [f"<th>{(escape (get row 0))}</th>"
                   f"<th>{(escape (get row 1))}</th>"]]
        (for [column-number [2 3]]
          (let [form (get row column-number)
                position [mood (get row 1) column-number]
                value (escape (alphabet form))]
            (.append cells
              (cond
                (= position gap)
                  (if answer
                    f"<td><strong>{value}</strong></td>"
                    "<td class=\"gap\">?</td>")
                (or (= form "---") (in position visible)) f"<td>{value}</td>"
                True "<td></td>"))))
        (.append body (+ "<tr>" (.join "" cells) "</tr>"))))
    (+ "<table class=\"conjugation\"><thead><tr>"
       header
       "</tr></thead><tbody>"
       (.join "" body)
       "</tbody></table>")))

(defn conjugation [table name [alphabet identity]]
  (require-columns table ["Tense/Mood" "Person" "Singular" "Plural"])
  (let [mood ""
        positions (set)
        present-first ""
        preterite-first ""
        notes []]
    (for [row table.rows]
      (when (get row 0) (setv mood (get row 0)))
      (when (or (not mood) (not (get row 1)))
        (raise (ValueError f"{table.path}: each form needs a tense/mood and person")))
      (let [position [mood (get row 1)]]
        (when (in (tuple position) positions)
          (raise (ValueError f"{table.path}: duplicate tense/mood and person {position}")))
        (.add positions (tuple position))
        (when (= position ["Present" "1"])
          (setv present-first (get row 2)))
        (when (= position ["Preterite" "1"])
          (setv preterite-first (get row 2)))))
    (when (or (not present-first) (= present-first "---")
              (not preterite-first) (= preterite-first "---"))
      (raise (ValueError f"{table.path}: expected first-person singular present and preterite hints")))
    (setv mood "")
    (for [row table.rows]
      (when (get row 0) (setv mood (get row 0)))
      (for [column-number [2 3]]
        (let [form (get row column-number)
              person (get row 1)
              gap [mood person column-number]]
          (when (and form (!= form "---"))
            (let [visible (if (= gap ["Present" "1" 2])
                            [["Preterite" "1" 2]]
                            [["Present" "1" 2]])
                  column (get table.columns column-number)
                  label f"{(alphabet table.path.stem)} {mood} {person} {column}"]
              (.append notes
                (genanki.Note
                  :model conjugation-model
                  :fields [(escape label)
                           (conjugation-table-html table.columns table.rows gap visible False alphabet)
                           (conjugation-table-html table.columns table.rows gap visible True alphabet)]
                  :guid (genanki.guid_for "gothic-anki" name mood person column))))))))
    notes))

(defn source-kind [path]
  (let [parts (list (getattr path "parts"))
        directories (cut parts 0 -1)
        stem (getattr path "stem")]
    (cond
      (in "Vocabulary" directories) "vocabulary"
      (= stem "Prepositions") "preposition"
      (in "Declensions" directories) "declension"
      (in "Conjugations" directories) "conjugation"
      True "exercise")))

(defn handler-for [path]
  (let [kind (source-kind path)]
    (cond
      (= kind "vocabulary") vocabulary
      (= kind "preposition") preposition
      (= kind "declension") declension
      (= kind "conjugation") conjugation
      True exercise)))

(defn tags-for [path]
  (let [kind (source-kind path)
        tags [f"kind::{kind}"]]
    (when (= kind "vocabulary")
      (.append tags f"vocab::{(get (vocabulary-category path) 1)}"))
    (when (= kind "exercise")
      (.append tags (if (= path.stem "Pluralize")
                      "task::pluralize"
                      "task::translate")))
    tags))

(setv latin-letters "abgdeqzhþiklmnjuprstwfxƕo"
      gothic-letters "𐌰𐌱𐌲𐌳𐌴𐌵𐌶𐌷𐌸𐌹𐌺𐌻𐌼𐌽𐌾𐌿𐍀𐍂𐍃𐍄𐍅𐍆𐍇𐍈𐍉"
      alphabet (dict (zip latin-letters gothic-letters)))

(defn gothic-word [word]
  (.join "" (gfor char word (.get alphabet (.lower char) char))))

(setv word-pattern r"[A-Za-zþÞƕǶ]+"
      case-pattern r"[NGDAV]"
      gothic-token
        (re.compile
          (.join " | "
            [rf"(?P<annotation> \( (?P<case>{case-pattern}) [ ] (?P<form>{word-pattern}) \) )"
             rf"(?P<case_suffix> [ ] \+ [ ] {case-pattern} \b)"
             rf"(?P<word> {word-pattern})"])
          re.VERBOSE)
      preposition-token
        (re.compile
          (+ rf"(?P<prep> \b{word-pattern})"
             rf"(?P<case_suffix> \s+ \+ \s+ {case-pattern} \b)")
          re.VERBOSE))

(defn gothic-text [text [alphabet identity]]
  "Transliterate Gothic text while retaining case labels in source notation."
  (re.sub gothic-token
    (fn [match]
      (cond
        (= match.lastgroup "annotation")
          (+ "(" (.group match "case") " "
             (alphabet (.group match "form")) ")")
        (= match.lastgroup "word") (alphabet (.group match))
        True (.group match)))
    text))

(defn english-text [text [alphabet identity]]
  "Transliterate Gothic prepositions written as WORD + CASE in English text."
  (re.sub preposition-token
    (fn [match]
      (+ (alphabet (.group match "prep")) (.group match "case_suffix")))
    text))

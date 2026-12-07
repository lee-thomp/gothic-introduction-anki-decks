.DEFAULT_GOAL := all

output := Gothic.apkg
styles := anki.css

# The substitution here gets around some awkward handling of spaces in file
# names within Make
sources := $(subst Lesson ,Lesson\ ,$(wildcard Gothic/*.orgtbl Gothic/*/*.orgtbl Gothic/*/*/*.orgtbl))
tsvs := $(subst Gothic/,build/Gothic/,$(subst .orgtbl,.tsv,$(sources)))
# Directory mtimes also catch removals from the wildcard source list
source_dirs := $(subst Lesson ,Lesson\ ,$(wildcard Gothic/ Gothic/*/ Gothic/*/*/))

include anki-common/anki.mk

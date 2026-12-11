.DEFAULT_GOAL := all

latin_output := Gothic.apkg
gothic_output := Gothic-Script.apkg
source_root := deck
styles := anki.css

sources := $(wildcard $(source_root)/*.orgtbl $(source_root)/*/*.orgtbl $(source_root)/*/*/*.orgtbl $(source_root)/*/*/*/*.orgtbl)
tsvs := $(patsubst $(source_root)/%.orgtbl,build/%.tsv,$(sources))
# Directory mtimes also catch removals from the wildcard source list
source_dirs := $(wildcard $(source_root)/ $(source_root)/*/ $(source_root)/*/*/ $(source_root)/*/*/*/)

include orgtbl-anki/anki.mk

.PHONY: all
all: $(latin_output) $(gothic_output)

build/%.py: %.hy
	mkdir -p $(@D)
	$(HY2PY) --output "$@" "$<"

build/build_deck.py: build/deck.py
build/build_latin_script.py build/build_gothic_script.py: build/build_deck.py

$(latin_output): $(tsvs) $(source_dirs) build/build_latin_script.py build/anki_common.py $(styles)
	$(PYTHON) build/build_latin_script.py -o "$@" $(tsvs)

$(gothic_output): $(tsvs) $(source_dirs) build/build_gothic_script.py build/anki_common.py $(styles)
	$(PYTHON) build/build_gothic_script.py -o "$@" $(tsvs)

.PHONY: clean
clean:
	rm -rf build/ "$(latin_output)" "$(gothic_output)"

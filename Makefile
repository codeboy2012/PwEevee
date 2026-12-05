# Entry points; the real work is in scripts/. Prefer a stock decrypted Spotify IPA named the way
# the decrypted releases are; otherwise fall back to the first file in ipa/.
IPA ?= $(firstword $(wildcard ipa/com.spotify.client_v*.ipa) $(wildcard ipa/*.ipa))

# Include the Safari link opener unless SAFARI=0 is requested.
SAFARI ?= 1
SAFARI_ARG := $(if $(filter 0,$(SAFARI)),--no-safari,)

# What goes on the phone is the mod alone. FLEX is the inspector `make trees` reads the screens
# through, so it rides along only when it is asked for: make install FLEX=1. (A make target cannot
# take --flex; make would read that as an option of its own.)
FLEX ?= 0
FLEX_ARG := $(if $(filter 0,$(FLEX)),--no-flex,)

# The version this build reports, independent of update.json's stable/nightly/alpha channel versions.
# A release build names itself: make release VERSION=3.5.9. Left empty, update.json's version is used.
VERSION ?=

# A local install is renamed and re-iconed so it is told apart from the released app on the home
# screen.
# A picture to bake into the Custom icon slot (Mod > App icon > Custom icon). The in-app editor cannot
# write Spotify's folder on a signed sideload, so this is how your own picture gets there: 
# make build CUSTOM_ICON=~/mine.png
CUSTOM_ICON ?=
CUSTOM_ICON_ARG := $(if $(CUSTOM_ICON),--custom-icon "$(CUSTOM_ICON)",)

DEV_NAME ?= PwEevee.dev
DEV_ICON ?= docs/icon.png

.PHONY: build release install trees session log flags
build:    ## FLEX + glass IPA into out/
	VERSION="$(VERSION)" bash ./scripts/pipeline.sh $(IPA) $(SAFARI_ARG) $(CUSTOM_ICON_ARG)
release:  ## glass only, no FLEX
	VERSION="$(VERSION)" bash ./scripts/pipeline.sh $(IPA) $(SAFARI_ARG) --no-flex $(CUSTOM_ICON_ARG)
install:  ## build, sign with your certificate, push to the phone on USB (FLEX=1 to take FLEX too)
	VERSION="$(VERSION)" bash ./scripts/pipeline.sh $(IPA) $(SAFARI_ARG) --install $(FLEX_ARG) --name "$(DEV_NAME)" --icon "$(DEV_ICON)" $(CUSTOM_ICON_ARG) -o out/PwEevee.dev.ipa
trees:    ## record per-screen view trees into trees/ (needs a FLEX build on the phone)
	./scripts/record-trees.py
session:  ## record clean trees screen by screen into trees/clean/, Enter per snapshot, n for the next screen (SCREENS="playlist artist" for some)
	./scripts/record-session.py $(SCREENS)
log:     ## stream the tweak's log lines from the phone
	./scripts/dump-log.sh
flags:    ## regenerate tweak/Sources/Shared/Flags/SGFlagList.m, Spotify's remote-config flags, from the IPA
	python3 ./scripts/extract-flags.py "$(IPA)"

.PHONY: check-base
check-base:  ## check that ipa/ holds a stock decrypted Spotify the tree can build on
	python3 ./scripts/check-base-ipa.py $(IPA)

.PHONY: test-safari
test-safari:  ## link routing, lifecycle and extension packaging regression checks
	node --test tests/open-spotify/*.test.cjs
	python3 -m unittest discover -s tests/open-spotify -p 'test_*.py'

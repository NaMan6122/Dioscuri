SHELL := /bin/bash
SERVER ?= HyveMind.local

.PHONY: help server client bundle check status uninstall

help:
	@echo "Dioscuri"
	@echo
	@echo "  make server              Set up this Mac as the Spotify server"
	@echo "  make client              Set up this Mac as a client"
	@echo "  make client SERVER=...   Client pointing at a specific server"
	@echo "  make bundle              Rebuild dist/dioscuri-client.zip"
	@echo "  make check               Syntax-check the scripts"
	@echo "  make status              Show health and Snapcast status"
	@echo "  make uninstall           Stop and remove the LaunchAgents"

server:
	./setup.sh server

client:
	./setup.sh client "$(SERVER)"

bundle:
	@mkdir -p dist/dioscuri-client/patches
	@cp -p setup.sh build-snapclient.sh status.sh uninstall.sh spotify-tap.py \
		README.md LICENSE CONTRIBUTORS.md Makefile CLIENT-README.txt SOCIAL.md dist/dioscuri-client/
	@cp -p patches/snapclient-coreaudio-fix.patch dist/dioscuri-client/patches/
	@rm -rf dist/dioscuri-client/assets
	@cp -R assets dist/dioscuri-client/assets
	@chmod +x dist/dioscuri-client/setup.sh \
		dist/dioscuri-client/build-snapclient.sh \
		dist/dioscuri-client/status.sh \
		dist/dioscuri-client/uninstall.sh \
		dist/dioscuri-client/spotify-tap.py
	@cd dist && rm -f dioscuri-client.zip && zip -q -r dioscuri-client.zip dioscuri-client
	@echo "Built dist/dioscuri-client.zip"

check:
	@bash -n setup.sh build-snapclient.sh status.sh uninstall.sh
	@python3 -m py_compile spotify-tap.py
	@echo "Syntax OK"

status:
	./status.sh

uninstall:
	./uninstall.sh

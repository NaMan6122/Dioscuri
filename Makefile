SHELL := /bin/bash
SERVER ?= HyveMind.local

.PHONY: help server client bundle check status uninstall

help:
	@echo "Spotify Stereo"
	@echo
	@echo "  make server              Set up this Mac as the Spotify server"
	@echo "  make client              Set up this Mac as a client"
	@echo "  make client SERVER=...   Client pointing at a specific server"
	@echo "  make bundle              Rebuild dist/spotify-stereo-client.zip"
	@echo "  make check               Syntax-check the scripts"
	@echo "  make status              Show health and Snapcast status"
	@echo "  make uninstall           Stop and remove the LaunchAgents"

server:
	./setup.sh server

client:
	./setup.sh client "$(SERVER)"

bundle:
	@mkdir -p dist/spotify-stereo-client/patches
	@cp -p setup.sh build-snapclient.sh status.sh uninstall.sh spotify-tap.py \
		README.md LICENSE CONTRIBUTORS.md Makefile dist/spotify-stereo-client/
	@cp -p patches/snapclient-coreaudio-fix.patch dist/spotify-stereo-client/patches/
	@rm -rf dist/spotify-stereo-client/assets
	@cp -R assets dist/spotify-stereo-client/assets
	@chmod +x dist/spotify-stereo-client/setup.sh \
		dist/spotify-stereo-client/build-snapclient.sh \
		dist/spotify-stereo-client/status.sh \
		dist/spotify-stereo-client/uninstall.sh \
		dist/spotify-stereo-client/spotify-tap.py
	@cd dist && rm -f spotify-stereo-client.zip && zip -q -r spotify-stereo-client.zip spotify-stereo-client
	@echo "Built dist/spotify-stereo-client.zip"

check:
	@bash -n setup.sh build-snapclient.sh status.sh uninstall.sh
	@python3 -m py_compile spotify-tap.py
	@echo "Syntax OK"

status:
	./status.sh

uninstall:
	./uninstall.sh

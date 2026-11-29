#!/usr/bin/env bash
#
# Build a patched Snapclient for macOS.
#
# Homebrew's snapclient 0.35.0 crashes on macOS 26/27 when audio starts
# (uninitialized lastChunkTick + unchecked AudioQueue calls). This script
# builds the same version from source with a small fix and installs it under
# ~/.config/spotify-stereo/bin/snapclient.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
VERSION="${SNAPCAST_VERSION:-0.35.0}"
BUILD_ROOT="$ROOT/.build"
SRC="$BUILD_ROOT/snapcast-$VERSION"
BUILD="$BUILD_ROOT/snapcast-build-$VERSION"
OUT_DIR="$HOME/.config/spotify-stereo/bin"
OUT="$OUT_DIR/snapclient"
PATCH="$ROOT/patches/snapclient-coreaudio-fix.patch"

if [[ ! -f "$PATCH" ]]; then
    echo "Missing patch: $PATCH" >&2
    exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is required." >&2
    exit 1
fi

echo "==> Build dependencies"
for pkg in cmake boost pkgconf; do
    if ! brew list --versions "$pkg" >/dev/null 2>&1; then
        brew install "$pkg"
    fi
done

mkdir -p "$BUILD_ROOT" "$OUT_DIR"

if [[ ! -d "$SRC/.git" ]]; then
    echo "==> Fetching Snapcast v$VERSION"
    rm -rf "$SRC"
    git clone --depth 1 --branch "v$VERSION" https://github.com/snapcast/snapcast.git "$SRC"
fi

if ! grep -q "lastChunkTick = chronos::getTickCount" "$SRC/client/player/coreaudio_player.cpp"; then
    echo "==> Applying CoreAudio fix"
    patch -p1 -d "$SRC" < "$PATCH"
fi

echo "==> Building Snapclient"
cmake -S "$SRC" -B "$BUILD" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTS=OFF
cmake --build "$BUILD" --target snapclient -j "$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

BIN=""
for candidate in "$SRC/bin/snapclient" "$BUILD/bin/snapclient"; do
    if [[ -x "$candidate" ]]; then
        BIN="$candidate"
        break
    fi
done

if [[ -z "$BIN" ]]; then
    echo "Could not find the built snapclient binary." >&2
    exit 1
fi

install -m 0755 "$BIN" "$OUT"
echo "==> Installed $OUT"
"$OUT" --version | head -1

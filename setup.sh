#!/usr/bin/env bash
#
# dioscuri: Spotify -> Snapcast across your Macs
#
# Usage:
#   ./setup.sh server [server-host]
#   ./setup.sh client [server-host]
#
# The "server" Mac plays Spotify in the official app, taps Spotify's audio with
# macOS Core Audio process taps, and distributes it with Snapcast. It also runs
# a Snapcast client so its own speakers play.
#
# The "client" Mac only runs Snapcast client.
#
set -euo pipefail

ROLE="${1:-}"
case "$ROLE" in
    server|client) ;;
    *)
        cat <<'USAGE'
Usage:
  ./setup.sh server [server-host]
  ./setup.sh client [server-host]

Examples:
  ./setup.sh server
  ./setup.sh client HyveMind.local
USAGE
        exit 1
        ;;
esac

if [[ "$(id -u)" -eq 0 ]]; then
    echo "Run this as your normal user, not with sudo/root." >&2
    exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is required. Install it from https://brew.sh first." >&2
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
SNAPWEB_VERSION="${SNAPWEB_VERSION:-0.9.3}"
BREW_PREFIX="$(brew --prefix)"
SNAPSERVER="$(command -v snapserver || true)"
SNAPCLIENT="$(command -v snapclient || true)"

echo "==> Installing required packages"
if [[ -z "$SNAPSERVER" || -z "$SNAPCLIENT" ]]; then
    brew install snapcast
    SNAPSERVER="$(command -v snapserver)"
    SNAPCLIENT="$(command -v snapclient)"
fi
if [[ "$ROLE" == "server" ]] && ! command -v uv >/dev/null 2>&1; then
    brew install uv
fi

if [[ "${SKIP_SNAPCLIENT_BUILD:-0}" == "1" ]]; then
    echo "==> Using Homebrew Snapclient (SKIP_SNAPCLIENT_BUILD=1)"
else
    echo "==> Building patched Snapclient for macOS"
    "$ROOT_DIR/build-snapclient.sh"
    SNAPCLIENT="$HOME/.config/dioscuri/bin/snapclient"
fi

SNAPCAST_PREFIX="$(brew --prefix snapcast)"
SNAPWEB="$SNAPCAST_PREFIX/share/snapserver/snapweb"

LOCAL_NAME="$(scutil --get LocalHostName)"
LOCAL_HOST="${LOCAL_NAME}.local"
HOST_ID="$(printf '%s' "$LOCAL_NAME" | tr -cd '[:alnum:]-')"
[[ -n "$HOST_ID" ]] || HOST_ID="mac"
HW_UUID="$(ioreg -rd1 -c IOPlatformExpertDevice 2>/dev/null | awk -F'"' '/IOPlatformUUID/ {print $4}')"
if [[ -n "$HW_UUID" ]]; then
    HOST_ID="$HOST_ID-${HW_UUID:0:4}"
fi

if [[ "$ROLE" == "server" ]]; then
    SERVER_HOST="${2:-${SERVER_HOST:-$LOCAL_HOST}}"
else
    SERVER_HOST="${2:-${SERVER_HOST:-HyveMind.local}}"
fi

CONFIG_DIR="$HOME/.config/dioscuri"
DATA_DIR="$CONFIG_DIR/data"
LOG_DIR="$HOME/Library/Logs/dioscuri"
AGENT_DIR="$HOME/Library/LaunchAgents"
SERVER_LABEL="com.dioscuri.snapserver"
CLIENT_LABEL="com.dioscuri.snapclient"
VENV_DIR="$CONFIG_DIR/venv"
TAP_PYTHON="$VENV_DIR/bin/python"
TAP_SCRIPT="$CONFIG_DIR/spotify-tap.py"
PCMTAP="$VENV_DIR/bin/pcmtap"

mkdir -p "$CONFIG_DIR" "$DATA_DIR" "$LOG_DIR" "$AGENT_DIR"

# Migrate from the old Spotify Stereo service names, if present.
for old_label in com.spotify-stereo.snapserver com.spotify-stereo.snapclient; do
    launchctl bootout "gui/$UID/$old_label" 2>/dev/null || true
    rm -f "$AGENT_DIR/$old_label.plist"
done

load_agent() {
    local label="$1"
    local plist="$AGENT_DIR/$label.plist"

    plutil -lint "$plist" >/dev/null
    launchctl bootout "gui/$UID/$label" 2>/dev/null || true
    launchctl bootout "gui/$UID" "$plist" 2>/dev/null || true
    launchctl bootstrap "gui/$UID" "$plist"
    launchctl enable "gui/$UID/$label" 2>/dev/null || true
    launchctl kickstart -k "gui/$UID/$label" 2>/dev/null || true
}

if [[ "$ROLE" == "server" ]]; then
    SNAPWEB="$CONFIG_DIR/snapweb"
    if [[ ! -f "$SNAPWEB/index.html" ]]; then
        echo "==> Installing Snapweb control panel"
        mkdir -p "$SNAPWEB"
        SNAPWEB_ZIP="$CONFIG_DIR/snapweb.zip"
        if curl -fsSL "https://github.com/snapcast/snapweb/releases/download/v$SNAPWEB_VERSION/snapweb.zip" -o "$SNAPWEB_ZIP" \
            && unzip -q -o "$SNAPWEB_ZIP" -d "$SNAPWEB"; then
            rm -f "$SNAPWEB_ZIP"
        else
            echo "Warning: could not download Snapweb; the web panel will show a placeholder." >&2
            SNAPWEB="$SNAPCAST_PREFIX/share/snapserver/snapweb"
        fi
    fi

    echo "==> Creating Spotify capture environment"
    if [[ ! -x "$TAP_PYTHON" ]]; then
        uv venv "$VENV_DIR" --python 3.12
    fi
    uv pip install --python "$TAP_PYTHON" pcmtap numpy soxr

    echo "==> Installing Spotify tap script"
    install -m 0755 "$ROOT_DIR/spotify-tap.py" "$TAP_SCRIPT"

    echo "==> Checking System Audio Recording permission"
    PERMISSION="$("$TAP_PYTHON" -c 'import pcmtap; print(pcmtap.permission_status())' 2>/dev/null || echo unknown)"
    if [[ "$PERMISSION" != "granted" ]]; then
        echo "    A macOS permission dialog will appear. Click Allow."
        "$PCMTAP" permission --request || true
        PERMISSION="$("$TAP_PYTHON" -c 'import pcmtap; print(pcmtap.permission_status())' 2>/dev/null || echo unknown)"
    fi
    if [[ "$PERMISSION" != "granted" ]]; then
        echo "Warning: System Audio Recording permission is '$PERMISSION'." >&2
        echo "Enable pcmtap-helper in System Settings > Privacy & Security >" >&2
        echo "Screen & System Audio Recording, then rerun ./setup.sh server." >&2
    fi

    echo "==> Writing Snapserver config"
    cat > "$CONFIG_DIR/snapserver.conf" <<EOF
# Generated by dioscuri/setup.sh
#
# Spotify desktop app -> Core Audio process tap -> Snapserver -> both Macs.
# Play Spotify on THIS Mac ("This Mac" in the device picker).
# Tune "buffer" below if you get dropouts (higher) or want less latency (lower).

[server]
threads = -1
datadir = $DATA_DIR
mdns_enabled = true

[http]
enabled = true
bind_to_address = ::
port = 1780
doc_root = $SNAPWEB
host = $SERVER_HOST

[tcp-control]
enabled = true
port = 1705

[tcp-streaming]
enabled = true
port = 1704

[stream]
sampleformat = 48000:16:2
codec = pcm
chunk_ms = 20
buffer = 400
send_to_muted = false
source = process://$TAP_PYTHON?name=Spotify&params=$TAP_SCRIPT&idle_threshold=750&log_stderr=true

[streaming_client]
initial_volume = 100

[logging]
filter = *:info
EOF

    echo "==> Writing Snapserver LaunchAgent"
    cat > "$AGENT_DIR/$SERVER_LABEL.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$SERVER_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$SNAPSERVER</string>
        <string>--config</string>
        <string>$CONFIG_DIR/snapserver.conf</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>ThrottleInterval</key>
    <integer>5</integer>
    <key>StandardOutPath</key>
    <string>$LOG_DIR/snapserver.log</string>
    <key>StandardErrorPath</key>
    <string>$LOG_DIR/snapserver.log</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>$BREW_PREFIX/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
        <key>HOME</key>
        <string>$HOME</string>
    </dict>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
</dict>
</plist>
EOF
fi

echo "==> Writing Snapclient LaunchAgent"
cat > "$AGENT_DIR/$CLIENT_LABEL.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$CLIENT_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$SNAPCLIENT</string>
        <string>--hostID</string>
        <string>$HOST_ID</string>
        <string>--player</string>
        <string>coreaudio</string>
        <string>--mixer</string>
        <string>software</string>
        <string>--logsink</string>
        <string>stdout</string>
        <string>tcp://$SERVER_HOST:1704</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>ThrottleInterval</key>
    <integer>5</integer>
    <key>StandardOutPath</key>
    <string>$LOG_DIR/snapclient.log</string>
    <key>StandardErrorPath</key>
    <string>$LOG_DIR/snapclient.log</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>$BREW_PREFIX/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
        <key>HOME</key>
        <string>$HOME</string>
    </dict>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
</dict>
</plist>
EOF

if [[ "$ROLE" == "server" ]]; then
    echo "==> Starting Snapserver"
    load_agent "$SERVER_LABEL"
    sleep 1
fi

echo "==> Starting Snapclient"
load_agent "$CLIENT_LABEL"

cat <<EOF

Done.

Role:          $ROLE
Server:        $SERVER_HOST
Web control:   http://$SERVER_HOST:1780
Logs:          $LOG_DIR
Config:        $CONFIG_DIR

Next:
  1. Make sure this Mac's sound output is "MacBook Pro Speakers".
  2. Open Spotify on the server Mac and select "This Mac" / "This Computer"
     in the device picker, then press play.
  3. For the second Mac, run: ./setup.sh client $SERVER_HOST

EOF

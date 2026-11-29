#!/usr/bin/env bash
#
# Quick health check for the Spotify/Snapcast setup.
#
set -u

UID_NUM="$(id -u)"
LABELS=(
    "com.spotify-stereo.snapserver"
    "com.spotify-stereo.snapclient"
)

echo "== LaunchAgents =="
for label in "${LABELS[@]}"; do
    if launchctl print "gui/$UID_NUM/$label" >/dev/null 2>&1; then
        echo "  $label: loaded"
    else
        echo "  $label: not loaded"
    fi
done

echo
echo "== Processes =="
pgrep -fl 'snapserver|snapclient|spotify-tap|pcmtap-helper' || echo "  (none)"

echo
echo "== Spotify tap permission =="
if [[ -x "$HOME/.config/spotify-stereo/venv/bin/python" ]]; then
    "$HOME/.config/spotify-stereo/venv/bin/python" -c \
        'import pcmtap; print("  " + pcmtap.permission_status())' 2>/dev/null \
        || echo "  (could not read pcmtap status)"
else
    echo "  (capture environment not installed)"
fi

echo
echo "== Snapserver ports =="
lsof -nP -iTCP:1704 -iTCP:1705 -iTCP:1780 -sTCP:LISTEN 2>/dev/null || echo "  (nothing listening)"

echo
echo "== Snapserver status =="
status_json="$(curl -s --max-time 2 \
    -H 'Content-Type: application/json' \
    -d '{"id":1,"jsonrpc":"2.0","method":"Server.GetStatus"}' \
    http://127.0.0.1:1780/jsonrpc 2>/dev/null || true)"

if [[ -z "$status_json" ]]; then
    echo "  Could not reach http://127.0.0.1:1780/jsonrpc"
else
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$status_json" | python3 -m json.tool 2>/dev/null || printf '%s\n' "$status_json"
    else
        printf '%s\n' "$status_json"
    fi
fi

echo
echo "== Recent logs =="
for f in "$HOME/Library/Logs/spotify-stereo/snapserver.log" \
         "$HOME/Library/Logs/spotify-stereo/snapclient.log"; do
    if [[ -f "$f" ]]; then
        echo "--- $f ---"
        tail -n 20 "$f"
    fi
done
